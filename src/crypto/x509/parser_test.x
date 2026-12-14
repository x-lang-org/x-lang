// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/parser_test.go
module x509

import bytes
import crypto.ecdsa
import crypto.elliptic
import crypto.rand
import crypto.x509.pkix
import encoding.asn1
import encoding.pem
import os
import reflect
import strings
import testing
import time
import "golang.org/x/crypto/cryptobyte/asn1" as cryptobyte_asn1

export function test_parse_asn1_string(mutable t: &testing::T) {
    let tests: [struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string }] = [struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string } {
        name: "T61String",
        tag: cryptobyte_asn1::T61_STRING,
        value: [0xbf, 0x61, 0x3f],
        expected: "¿a?" as string,
    }, struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string } {
        name: "PrintableString",
        tag: cryptobyte_asn1::PRINTABLE_STRING,
        value: [80, 81, 82],
        expected: "PQR" as string,
    }, struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string } {
        name: "PrintableString (invalid)",
        tag: cryptobyte_asn1::PRINTABLE_STRING,
        value: [1, 2, 3],
        expected_err: "invalid PrintableString",
    }, struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string } {
        name: "UTF8String",
        tag: cryptobyte_asn1::UTF8_STRING,
        value: [80, 81, 82],
        expected: "PQR" as string,
    }, struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string } {
        name: "UTF8String (invalid)",
        tag: cryptobyte_asn1::UTF8_STRING,
        value: [255],
        expected_err: "invalid UTF-8 string",
    }, struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string } {
        name: "BMPString",
        tag: asn1::TAG_BMP_STRING as cryptobyte_asn1::Tag,
        value: [80, 81],
        expected: "偑" as string,
    }, struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string } {
        name: "BMPString (invalid length)",
        tag: asn1::TAG_BMP_STRING as cryptobyte_asn1::Tag,
        value: [255],
        expected_err: "invalid BMPString",
    }, struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string } {
        name: "BMPString (invalid surrogate)",
        tag: asn1::TAG_BMP_STRING as cryptobyte_asn1::Tag,
        value: [80, 81, 216, 1],
        expected_err: "invalid BMPString",
    }, struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string } {
        name: "BMPString (invalid noncharacter 0xfdd1)",
        tag: asn1::TAG_BMP_STRING as cryptobyte_asn1::Tag,
        value: [80, 81, 253, 209],
        expected_err: "invalid BMPString",
    }, struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string } {
        name: "BMPString (invalid noncharacter 0xffff)",
        tag: asn1::TAG_BMP_STRING as cryptobyte_asn1::Tag,
        value: [80, 81, 255, 255],
        expected_err: "invalid BMPString",
    }, struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string } {
        name: "BMPString (invalid noncharacter 0xfffe)",
        tag: asn1::TAG_BMP_STRING as cryptobyte_asn1::Tag,
        value: [80, 81, 255, 254],
        expected_err: "invalid BMPString",
    }, struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string } {
        name: "IA5String",
        tag: cryptobyte_asn1::IA5_STRING,
        value: [80, 81],
        expected: "PQ" as string,
    }, struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string } {
        name: "IA5String (invalid)",
        tag: cryptobyte_asn1::IA5_STRING,
        value: [255],
        expected_err: "invalid IA5String",
    }, struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string } {
        name: "NumericString",
        tag: asn1::TAG_NUMERIC_STRING as cryptobyte_asn1::Tag,
        value: [49, 50],
        expected: "12" as string,
    }, struct { name: string, tag: cryptobyte_asn1::Tag, value: [byte], expected: string, expected_err: string } {
        name: "NumericString (invalid)",
        tag: asn1::TAG_NUMERIC_STRING as cryptobyte_asn1::Tag,
        value: [80],
        expected_err: "invalid NumericString",
    }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (out, err) = parse_asn1_string(tc.tag, tc.value)
            if err != nil and err.error() != tc.expected_err {
                t.common.fatalf("parseASN1String returned unexpected error: got %q, want %q", err, tc.expected_err)
            } else if err == nil and tc.expected_err != "" {
                t.common.fatalf("parseASN1String didn't fail, expected: %s", tc.expected_err)
            }
            if out != tc.expected {
                t.common.fatalf("parseASN1String returned unexpected value: got %q, want %q", out, tc.expected)
            }
        })
    }
}

const POLICY_PEM = "-----BEGIN CERTIFICATE-----\nMIIGeDCCBWCgAwIBAgIUED9KQBi0ScBDoufB2mgAJ63G5uIwDQYJKoZIhvcNAQEL\nBQAwVTELMAkGA1UEBhMCVVMxGDAWBgNVBAoTD1UuUy4gR292ZXJubWVudDENMAsG\nA1UECxMERlBLSTEdMBsGA1UEAxMURmVkZXJhbCBCcmlkZ2UgQ0EgRzQwHhcNMjAx\nMDIyMTcwNDE5WhcNMjMxMDIyMTcwNDE5WjCBgTELMAkGA1UEBhMCVVMxHTAbBgNV\nBAoTFFN5bWFudGVjIENvcnBvcmF0aW9uMR8wHQYDVQQLExZTeW1hbnRlYyBUcnVz\ndCBOZXR3b3JrMTIwMAYDVQQDEylTeW1hbnRlYyBDbGFzcyAzIFNTUCBJbnRlcm1l\nZGlhdGUgQ0EgLSBHMzCCASIwDQYJKoZIhvcNAQEBBQADggEPADCCAQoCggEBAL2p\n75cMpx86sS2aH4r+0o8r+m/KTrPrknWP0RA9Kp6sewAzkNa7BVwg0jOhyamiv1iP\nCns10usoH93nxYbXLWF54vOLRdYU/53KEPNmgkj2ipMaTLuaReBghNibikWSnAmy\nS8RItaDMs8tdF2goKPI4xWiamNwqe92VC+pic2tq0Nva3Y4kvMDJjtyje3uduTtL\noyoaaHkrX7i7gE67psnMKj1THUtre1JV1ohl9+oOuyot4p3eSxVlrMWiiwb11bnk\nCakecOz/mP2DHMGg6pZ/BeJ+ThaLUylAXECARIqHc9UwRPKC9BfLaCX4edIoeYiB\nloRs4KdqLdg/I9eTwKkCAwEAAaOCAxEwggMNMB0GA1UdDgQWBBQ1Jn1QleGhwb0F\n1cOdd0LHDBOWjDAfBgNVHSMEGDAWgBR58ABJ6393wl1BAmU0ipAjmx4HbzAOBgNV\nHQ8BAf8EBAMCAQYwDwYDVR0TAQH/BAUwAwEB/zCBiAYDVR0gBIGAMH4wDAYKYIZI\nAWUDAgEDAzAMBgpghkgBZQMCAQMMMAwGCmCGSAFlAwIBAw4wDAYKYIZIAWUDAgED\nDzAMBgpghkgBZQMCAQMSMAwGCmCGSAFlAwIBAxMwDAYKYIZIAWUDAgEDFDAMBgpg\nhkgBZQMCAQMlMAwGCmCGSAFlAwIBAyYwggESBgNVHSEEggEJMIIBBTAbBgpghkgB\nZQMCAQMDBg1ghkgBhvhFAQcXAwEGMBsGCmCGSAFlAwIBAwwGDWCGSAGG+EUBBxcD\nAQcwGwYKYIZIAWUDAgEDDgYNYIZIAYb4RQEHFwMBDjAbBgpghkgBZQMCAQMPBg1g\nhkgBhvhFAQcXAwEPMBsGCmCGSAFlAwIBAxIGDWCGSAGG+EUBBxcDARIwGwYKYIZI\nAWUDAgEDEwYNYIZIAYb4RQEHFwMBETAbBgpghkgBZQMCAQMUBg1ghkgBhvhFAQcX\nAwEUMBsGCmCGSAFlAwIBAyUGDWCGSAGG+EUBBxcDAQgwGwYKYIZIAWUDAgEDJgYN\nYIZIAYb4RQEHFwMBJDBgBggrBgEFBQcBCwRUMFIwUAYIKwYBBQUHMAWGRGh0dHA6\nLy9zc3Atc2lhLnN5bWF1dGguY29tL1NUTlNTUC9DZXJ0c19Jc3N1ZWRfYnlfQ2xh\nc3MzU1NQQ0EtRzMucDdjMA8GA1UdJAQIMAaAAQCBAQAwCgYDVR02BAMCAQAwUQYI\nKwYBBQUHAQEERTBDMEEGCCsGAQUFBzAChjVodHRwOi8vcmVwby5mcGtpLmdvdi9i\ncmlkZ2UvY2FDZXJ0c0lzc3VlZFRvZmJjYWc0LnA3YzA3BgNVHR8EMDAuMCygKqAo\nhiZodHRwOi8vcmVwby5mcGtpLmdvdi9icmlkZ2UvZmJjYWc0LmNybDANBgkqhkiG\n9w0BAQsFAAOCAQEAA751TycC1f/WTkHmedF9ZWxP58Jstmwvkyo8bKueJ0eF7LTG\nBgQlzE2B9vke4sFhd4V+BdgOPGE1dsGzllYKCWg0BhkCBs5kIJ7F6Ay6G1TBuGU1\nIe8247GL+P9pcC5TVvXHC/62R2w3DuD/vAPLbYEbSQjobXlsqt8Kmtd6yK/jVuDV\nBTZMdZmvoNtjemqmgcBXHsf0ctVm0m6tH5uYqyVxu8tfyUis6Cf303PHj+spWP1k\ngc5PYnVF0ot7qAmNFENIpbKg3BdusBkF9rGxLaDSUBvSc7+s9iQz9d/iRuAebrYu\n+eqUlJ2lsjS1U8qyPmlH+spfPNbAEQEsuP32Aw==\n-----END CERTIFICATE-----\n"

export function test_policy_parse(mutable t: &testing::T) {
    let (b, _) = pem::decode(POLICY_PEM as [byte])
    let (c, err) = parse_certificate(b.bytes)
    if err != nil {
        t.common.fatal(err)
    }
    if c.policies.length() != 9 {
        t.common.errorf("unexpected number of policies: got %d, want %d", c.policies.length(), 9)
    }
    if c.policy_mappings.length() != 9 {
        t.common.errorf("unexpected number of policy mappings: got %d, want %d", c.policy_mappings.length(), 9)
    }
    if not c.require_explicit_policy_zero {
        t.common.error("expected RequireExplicitPolicyZero to be set")
    }
    if not c.inhibit_policy_mapping_zero {
        t.common.error("expected InhibitPolicyMappingZero to be set")
    }
    if not c.inhibit_any_policy_zero {
        t.common.error("expected InhibitAnyPolicyZero to be set")
    }
}

export function test_parse_policies(mutable t: &testing::T) {
    for tc in ["testdata/policy_leaf_duplicate.pem", "testdata/policy_leaf_invalid.pem"] {
        t.run(tc, function(mutable t: &testing::T) {
            let (b, mutable err) = os::read_file(tc)
            if err != nil {
                t.common.fatal(err)
            }
            let (p, _) = pem::decode(b)
            (_, err) = parse_certificate(p.bytes)
            if err == nil {
                t.common.error("parsing should've failed")
            }
        })
    }
}

export function test_parse_certificate_negative_max_path_length(mutable t: &testing::T) {
    let certs = ["\n-----BEGIN CERTIFICATE-----\nMIIByTCCATKgAwIBAgIBATANBgkqhkiG9w0BAQsFADAPMQ0wCwYDVQQDEwRURVNU\nMB4XDTcwMDEwMTAwMTY0MFoXDTcwMDEwMjAzNDY0MFowDzENMAsGA1UEAxMEVEVT\nVDCBnzANBgkqhkiG9w0BAQEFAAOBjQAwgYkCgYEAsaHglFuSicTT8TKfipgsSi3N\nWb/TcvuAhanFF1VGB+vS95kO7yFqyfRgX3GgOwT0KlJVsVjPjghEGR9RGTSLqkTD\nUFbiBgm8+VEPMOrUtIHIHXhl+ye44AkOEStxfz7gjN/EAS2h8ffPKhvDTHOlShKw\nY3LQlxR0LdeJXq3eSqUCAwEAAaM1MDMwEgYDVR0TAQH/BAgwBgEB/wIB/zAdBgNV\nHQ4EFgQUrbrk0tqQAEsce8uYifP0BIVhuFAwDQYJKoZIhvcNAQELBQADgYEAIkhV\nZBj1ThT+eyh50XsoU570NUysTg3Nj/3lbkEolzdcE+wu0CPXvgxLRM6Y62u1ey82\n8d5VQHstzF4dXgc3W+O9UySa+CKdcHx/q7o7seOGXdysT0IJtAY3w66mFkuF7PIn\ny9b7M5t6pmWjb7N0QqGuWeNqi4ZvS8gLKmVEgGY=\n-----END CERTIFICATE-----\n", "\n-----BEGIN CERTIFICATE-----\nMIIByTCCATKgAwIBAgIBATANBgkqhkiG9w0BAQsFADAPMQ0wCwYDVQQDEwRURVNU\nMB4XDTcwMDEwMTAwMTY0MFoXDTcwMDEwMjAzNDY0MFowDzENMAsGA1UEAxMEVEVT\nVDCBnzANBgkqhkiG9w0BAQEFAAOBjQAwgYkCgYEAsaHglFuSicTT8TKfipgsSi3N\nWb/TcvuAhanFF1VGB+vS95kO7yFqyfRgX3GgOwT0KlJVsVjPjghEGR9RGTSLqkTD\nUFbiBgm8+VEPMOrUtIHIHXhl+ye44AkOEStxfz7gjN/EAS2h8ffPKhvDTHOlShKw\nY3LQlxR0LdeJXq3eSqUCAwEAAaM1MDMwEgYDVR0TAQH/BAgwBgEB/wIB/jAdBgNV\nHQ4EFgQUrbrk0tqQAEsce8uYifP0BIVhuFAwDQYJKoZIhvcNAQELBQADgYEAGjIr\nYGQc7Ods+BuKck7p+vpAMONM8SLEuUtKorCP3ecsO51MoA4/niLbgMHaOGNHwzMp\najg0zLbY0Dj6Ml0VZ+lS3rjgTEhYXc626eZkoQqgUzL1jhe3S0ZbSxxmHMBKjJFl\nd5l1tRhScKu2NBgm74nYmJxJYgvuTA38wGhRrGU=\n-----END CERTIFICATE-----\n"]
    for cert in certs {
        let (b, _) = pem::decode(cert as [byte])
        let (_, err) = parse_certificate(b.bytes)
        if err == nil or err.error() != "x509: invalid basic constraints" {
            t.common.errorf("ParseCertificate() = %v; want = \"x509: invalid basic constraints\"", err)
        }
    }
}

export function test_domain_name_valid(mutable t: &testing::T) {
    for tc in [struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "254 char label, name",
        dns_name: strings::repeat("a.a", 84) + "aaa",
        constraint: false,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "254 char label, constraint",
        dns_name: strings::repeat("a.a", 84) + "aaa",
        constraint: true,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "253 char label, name",
        dns_name: strings::repeat("a.a", 84) + "aa",
        constraint: false,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "253 char label, constraint",
        dns_name: strings::repeat("a.a", 84) + "aa",
        constraint: true,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "64 char single label, name",
        dns_name: strings::repeat("a", 64),
        constraint: false,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "64 char single label, constraint",
        dns_name: strings::repeat("a", 64),
        constraint: true,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "64 char label, name",
        dns_name: "a." + strings::repeat("a", 64),
        constraint: false,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "64 char label, constraint",
        dns_name: "a." + strings::repeat("a", 64),
        constraint: true,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "empty name, constraint",
        dns_name: "",
        constraint: true,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "empty label, name",
        dns_name: "a..a",
        constraint: false,
        valid: false,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "empty label, constraint",
        dns_name: "a..a",
        constraint: true,
        valid: false,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "period, name",
        dns_name: ".",
        constraint: false,
        valid: false,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "period, constraint",
        dns_name: ".",
        constraint: true,
        valid: false,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "valid, name",
        dns_name: "a.b.c",
        constraint: false,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "valid, constraint",
        dns_name: "a.b.c",
        constraint: true,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "leading period, name",
        dns_name: ".a.b.c",
        constraint: false,
        valid: false,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "leading period, constraint",
        dns_name: ".a.b.c",
        constraint: true,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "trailing period, name",
        dns_name: "a.",
        constraint: false,
        valid: false,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "trailing period, constraint",
        dns_name: "a.",
        constraint: true,
        valid: false,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "bare label, name",
        dns_name: "a",
        constraint: false,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "bare label, constraint",
        dns_name: "a",
        constraint: true,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "63 char single label, name",
        dns_name: strings::repeat("a", 63),
        constraint: false,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "63 char single label, constraint",
        dns_name: strings::repeat("a", 63),
        constraint: true,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "63 char label, name",
        dns_name: "a." + strings::repeat("a", 63),
        constraint: false,
        valid: true,
    }, struct { name: string, dns_name: string, constraint: boolean, valid: boolean } {
        name: "63 char label, constraint",
        dns_name: "a." + strings::repeat("a", 63),
        constraint: true,
        valid: true,
    }] {
        t.run(tc.name, function(mutable t: &testing::T) {
            let valid = domain_name_valid(tc.dns_name, tc.constraint)
            if tc.valid != valid {
                t.common.errorf("domainNameValid(%q, %t) = %v; want %v", tc.dns_name, tc.constraint, not tc.valid, tc.valid)
            }
            let mutable trimmed_name = tc.dns_name
            if tc.constraint and trimmed_name.length() > 1 and trimmed_name[0] == '.' {
                trimmed_name = trimmed_name[1..]
            }
            let (_, rev_valid) = domain_to_reverse_labels(trimmed_name)
            if valid != rev_valid {
                t.common.errorf("domainNameValid(%q, %t) = %t != domainToReverseLabels(%q) = %t", tc.dns_name, tc.constraint, valid, trimmed_name, rev_valid)
            }
        })
    }
}

export function test_roundtrip_weird_sa_ns(mutable t: &testing::T) {
    let (mutable k, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    let bad_names = ["baredomain", "baredomain.", strings::repeat("a", 255), strings::repeat("a", 65) + ".com"]
    let tmpl = &Certificate { email_addresses: bad_names, dns_names: bad_names }
    let mutable b: [byte] = nil
    (b, err) = create_certificate(rand::reader, tmpl, tmpl, &k.public_key, k)
    if err != nil {
        t.common.fatal(err)
    }
    (_, err) = parse_certificate(b)
    if err != nil {
        t.common.fatalf("Couldn't roundtrip certificate: %v", err)
    }
}

export function fuzz_domain_name_valid(mutable f: &testing::F) {
    f.fuzz(function(t: &testing::T, data: string) {
        domain_name_valid(data, false)
        domain_name_valid(data, true)
    })
}

export function test_parse_name_types(mutable t: &testing::T) {
    let (block, _) = pem::decode("\n-----BEGIN CERTIFICATE-----\nMIICGzCCAcGgAwIBAgIJAIZft7jy3RcpMAoGCCqGSM49BAMCMA8xDTALBgNVBAMM\nBFRlc3QwHhcNMjUwOTAyMTg0MzE3WhcNMjUxMDAyMTg0MzE3WjCCARUxIjAgBg0q\nhkiG9xIEAYS3CQIBDA91dGY4LXN0cmluZ/CfpooxHzAdBg0qhkiG9xIEAYS3CQIC\nBAxvY3RldC1zdHJpbmcxGDAWBg0qhkiG9xIEAYS3CQIDDQUBAgMEBTETMBEGDSqG\nSIb3EgQBhLcJAgQFADEVMBMGDSqGSIb3EgQBhLcJAgUwAgECMRQwEgYNKoZIhvcS\nBAGEtwkCBgIBKjEgMB4GDSqGSIb3EgQBhLcJAgcGDSqGSIb3EgQBhLcJAgcxGDAW\nBg0qhkiG9xIEAYS3CQIIAwUAqrvM3TEgMB4GDSqGSIb3EgQBhLcJAgkXDTI1MDkw\nMjE4NDMxN1oxFDASBg0qhkiG9xIEAYS3CQIKAQH/MFkwEwYHKoZIzj0CAQYIKoZI\nzj0DAQcDQgAE7M4zoqQtXbvGsudKaM5gd8emxyk68AFTjIYU4PO1AtiYX3wyL89k\nwbHjxgvmh/9aBg1LOj6kfsJIxULUmUpdzTAKBggqhkjOPQQDAgNIADBFAiBvKz3o\nALhCqKrRFLUbax6+tI1s1B14IPVk2ZHbBEou5gIhAOpvJRNj5qluPXKLXmZvIK8u\nOjUhiZoowYvborSS1EBK\n-----END CERTIFICATE-----\n\t" as [byte])
    let expected = {
        "1.2.840.113554.4.1.72585.2.1": "utf8-string🦊",
        "1.2.840.113554.4.1.72585.2.2": "octet-string" as [byte],
        "1.2.840.113554.4.1.72585.2.3": asn1::RawValue { tag: 13, bytes: [1, 2, 3, 4, 5], full_bytes: [13, 5, 1, 2, 3, 4, 5] },
        "1.2.840.113554.4.1.72585.2.4": nil,
        "1.2.840.113554.4.1.72585.2.5": asn1::RawValue { tag: asn1::TAG_SEQUENCE, is_compound: true, bytes: [1, 2], full_bytes: [0x30, 2, 1, 2] },
        "1.2.840.113554.4.1.72585.2.6": 42 as int64,
        "1.2.840.113554.4.1.72585.2.7": [1, 2, 840, 113554, 4, 1, 72585, 2, 7],
        "1.2.840.113554.4.1.72585.2.8": asn1::BitString { bit_length: 32, bytes: [0xaa, 0xbb, 0xcc, 0xdd] },
        "1.2.840.113554.4.1.72585.2.9": time::date(2025, 9, 2, 18, 43, 17, 0, time::utc),
        "1.2.840.113554.4.1.72585.2.10": true,
    }
    let (cert, mutable err) = parse_certificate(block.bytes)
    if err != nil {
        t.common.fatalf("ParseCertificate failed: %v", err)
    }
    for attr in cert.subject.names {
        {
            let (val, ok) = expected[attr.type.string()]
            if ok {
                if not reflect::deep_equal(attr.value, val) {
                    t.common.errorf("unexpected value for %s: got %v (%T), want %v (%T)", attr.type, attr.value, attr.value, val, val)
                }
            } else {
                t.common.errorf("unexpected attribute type: %s", attr.type)
            }
        }
    }
    let mutable extra = pkix::Name { extra_names: cert.subject.names }
    for i in 0..<extra.extra_names.length() {
        if extra.extra_names[i].value == nil {
            extra.extra_names[i].value = asn1::null_raw_value
        }
    }
    let mutable got: [byte] = nil
    (got, err) = asn1::marshal(extra.to_rdn_sequence())
    if err != nil {
        t.common.fatalf("asn1.Marshal failed: %v", err)
    }
    if not bytes::equal(got, cert.raw_subject) {
        t.common.errorf("unexpected marshaled RDNSequence: got %x, want %x", got, cert.raw_subject)
    }
}
