import bytes
import base64
import x509
import pkix
import testing

function main() {
    let pem = "-----BEGIN CERTIFICATE-----\nMIIC7zCCApagAwIBAgICMDkwCgYIKoZIzj0EAwIwGjEYMBYGA1UEAwwPZXh0LmV4\nYW1wbGUuY29tMB4XDTI2MDEwMTAwMDAwMFoXDTM1MTIzMDAwMDAwMFowGjEYMBYG\nA1UEAwwPZXh0LmV4YW1wbGUuY29tMFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE\nBi6T8A4tAS3PVgSkzKnenOXC12PU6U3KdP60YUiJtZChgRsOcjhDdMmezguyhXDB\njtPEbHss0NYiHnHZYmlt9qOCAcowggHGMBIGA1UdEwEB/wQIMAYBAf8CAQIwDgYD\nVR0PAQH/BAQDAgGmMHAGA1UdEQRpMGeCD2V4dC5leGFtcGxlLmNvbYIPYWx0LmV4\nYW1wbGUuY29thwTAAAIBhxAgAQ24AAAAAAAAAAAAAAABgRFhZG1pbkBleGFtcGxl\nLmNvbYYYaHR0cHM6Ly9leGFtcGxlLmNvbS9jZXJ0MCIGA1UdJQQbMBkGCCsGAQUF\nBwMBBggrBgEFBQcDAgYDKgMEMBkGA1UdIAQSMBAwBgYEKgMEBTAGBgRVHSAAMBIG\nA1UdJAEB/wQIMAaAAQGBAQAwCgYDVR02BAMCAQAwEwYDVR0hBAwwCjAIBgIqAwYC\nKgQwLAYDVR0eAQH/BCIwIKAQMA6CDC5leGFtcGxlLmNvbaEMMAqHCAoAAAD/AAAA\nMC0GA1UdHwQmMCQwIqAgoB6GHGh0dHA6Ly9jcmwuZXhhbXBsZS5jb20vYS5jcmww\nXQYIKwYBBQUHAQEEUTBPMCMGCCsGAQUFBzABhhdodHRwOi8vb2NzcC5leGFtcGxl\nLmNvbTAoBggrBgEFBQcwAoYcaHR0cDovL2NhLmV4YW1wbGUuY29tL2NhLmNydDAK\nBggqhkjOPQQDAgNHADBEAiBeU4xhuJRf63WNxNurr16jBg3Z5SHJh769lVOsq4m3\nkgIgf8Z15e+S5/IAgf9ZlxBpKgdbQpm/J3saMDF8RsPYBOg=\n-----END CERTIFICATE-----\n"
    when x509.pem_decode(pem) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: block) => {
            when x509.parse_certificate(block.bytes) is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: cert) => {
                    testing.is_true(cert.is_ca, "is ca")
                    testing.equal(cert.max_path_len, 2, "max path len")
                    testing.is_true(cert.basic_constraints_valid, "basic constraints valid")
                    testing.equal(cert.key_usage, 1 | 4 | 32 | 64, "key usage bits")
                    testing.equal(x509.key_usage_string(1), "digitalSignature", "key usage string")
                    testing.equal(cert.dns_names.length(), 2, "dns count")
                    testing.equal(cert.dns_names[1], "alt.example.com", "second dns")
                    testing.equal(cert.email_addresses.length(), 1, "email count")
                    testing.equal(cert.email_addresses[0], "admin@example.com", "email")
                    testing.equal(cert.uris.length(), 1, "uri count")
                    testing.equal(cert.uris[0], "https://example.com/cert", "uri")
                    testing.equal(cert.ip_addresses.length(), 2, "ip count")
                    testing.equal(cert.ip_addresses[0], "192.0.2.1", "ipv4")
                    testing.equal(cert.ip_addresses[1], "2001:db8::1", "ipv6")
                    testing.equal(cert.ext_key_usage.length(), 2, "eku count")
                    testing.equal(cert.ext_key_usage[0], 1, "eku server auth")
                    testing.equal(cert.ext_key_usage[1], 2, "eku client auth")
                    testing.equal(cert.unknown_ext_key_usage.length(), 1, "unknown eku")
                    testing.equal(cert.unknown_ext_key_usage[0], "1.2.3.4", "unknown eku oid")
                    testing.equal(x509.ext_key_usage_string(1), "serverAuth", "eku string")
                    testing.equal(x509.ext_key_usage_oid(2).dotted, "1.3.6.1.5.5.7.3.2", "eku oid")
                    testing.equal(cert.policies.length(), 2, "policies count")
                    testing.equal(cert.policies[0], "1.2.3.4.5", "policy 0")
                    testing.equal(cert.policy_identifiers[1], "2.5.29.32.0", "policy id 1")
                    testing.equal(cert.policy_mappings.length(), 1, "mapping count")
                    testing.equal(cert.policy_mappings[0].issuer_domain_policy, "1.2.3", "mapping issuer")
                    testing.equal(cert.policy_mappings[0].subject_domain_policy, "1.2.4", "mapping subject")
                    testing.equal(cert.require_explicit_policy, 1, "require explicit policy")
                    testing.is_true(cert.inhibit_policy_mapping_zero, "inhibit mapping zero")
                    testing.equal(cert.inhibit_policy_mapping, 0, "inhibit mapping value")
                    testing.is_true(cert.inhibit_any_policy_zero, "inhibit any zero")
                    testing.equal(cert.permitted_dns_domains.length(), 1, "permitted dns")
                    testing.equal(cert.permitted_dns_domains[0], ".example.com", "permitted dns val")
                    testing.is_true(cert.permitted_dns_domains_critical, "nc critical")
                    testing.equal(cert.excluded_ip_ranges.length(), 1, "excluded ip")
                    testing.equal(cert.excluded_ip_ranges[0], "10.0.0.0/8", "excluded ip v")
                    testing.equal(cert.crl_distribution_points.length(), 1, "crl dp")
                    testing.equal(cert.crl_distribution_points[0], "http://crl.example.com/a.crl", "crl url")
                    testing.equal(cert.ocsp_server.length(), 1, "ocsp")
                    testing.equal(cert.ocsp_server[0], "http://ocsp.example.com", "ocsp url")
                    testing.equal(cert.issuing_certificate_url.length(), 1, "issuing")
                    testing.equal(cert.issuing_certificate_url[0], "http://ca.example.com/ca.crt", "issuing url")
                    testing.equal(cert.unhandled_critical_extensions.length(), 0, "no unhandled critical")
                }
            }
        }
    }
    when x509.oid_new("1.2.840.113549.1.1.11") is {
        Result.ok(value: oid) => {
            testing.equal(x509.oid_string(oid), "1.2.840.113549.1.1.11", "oid string")
            testing.equal(x509.oid_string(oid), "1.2.840.113549.1.1.11", "oid equal")
            testing.is_true(x509.oid_equal_asn1_oid(oid, "1.2.840.113549.1.1.11"), "oid equal asn1")
            let mt = x509.oid_marshal_text(oid)
            let mt_str = bytes.to_string(mt)
            when mt_str is {
                Result.ok(value: mts) => { testing.equal(mts, "1.2.840.113549.1.1.11", "oid marshal text") }
                Result.error(problem: e) => { testing.fail("marshal text decode") }
            }
            when x509.oid_unmarshal_text(mt) is {
                Result.ok(value: o2) => { testing.is_true(x509.oid_equal(o2, oid), "oid unmarshal text") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when x509.oid_marshal_binary(oid) is {
                Result.ok(value: der) => {
                    when x509.oid_unmarshal_binary(der) is {
                        Result.ok(value: o3) => { testing.is_true(x509.oid_equal(o3, oid), "oid unmarshal binary") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when x509.oid_append_binary(oid, bytes.from_string("AB")) is {
                        Result.ok(value: appended) => { testing.equal(bytes.length(appended), bytes.length(der) + 2, "oid append binary") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when x509.oid_new("1.40") is {
        Result.ok(value: x) => { testing.fail("invalid oid accepted") }
        Result.error(problem: e) => { }
    }
    let mutable ints: [integer] = [1, 2, 840, 113549]
    when x509.oid_from_ints(ints) is {
        Result.ok(value: oid) => { testing.equal(x509.oid_string(oid), "1.2.840.113549", "oid from ints") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("x509 ext ok")
}
