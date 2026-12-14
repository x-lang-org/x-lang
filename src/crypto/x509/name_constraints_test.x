// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/name_constraints_test.go
module x509

import bytes
import crypto.ecdsa
import crypto.elliptic
import crypto.rand
import crypto.x509.pkix
import encoding.asn1
import encoding.hex
import encoding.pem
import fmt
import internal.testenv
import math.big
import net
import net.url
import os
import os.exec
import strconv
import strings
import sync
import testing
import time

// TEST_NAME_CONSTRAINTS_AGAINST_OPEN_SSL can be set to true to run tests
// against the system OpenSSL. This is disabled by default because Go
// cannot depend on having OpenSSL installed at testing time.
const TEST_NAME_CONSTRAINTS_AGAINST_OPEN_SSL = false

// DEBUG_OPEN_SSL_FAILURE can be set to true, when
// testNameConstraintsAgainstOpenSSL is also true, to cause
// intermediate files to be preserved for debugging.
const DEBUG_OPEN_SSL_FAILURE = false

struct NameConstraintsTest {
    name: string,
    roots: [ConstraintsSpec],
    intermediates: [[ConstraintsSpec]],
    leaf: LeafSpec,
    requested_ek_us: [ExtKeyUsage],
    expected_error: string,
    no_open_ssl: boolean,
    ignore_cn: boolean,
}

struct ConstraintsSpec {
    ok: [string],
    bad: [string],
    ekus: [string],
}

struct LeafSpec {
    sans: [string],
    ekus: [string],
    cn: string,
}

let name_constraints_tests: [NameConstraintsTest] = [NameConstraintsTest { name: "certificate generation process", roots: ([ConstraintsSpec])::with_length(1), leaf: LeafSpec { sans: ["dns:example.com"] } }, NameConstraintsTest {
    name: "single level of intermediate",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"] },
}, NameConstraintsTest {
    name: "two levels of intermediates",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec {}], [ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"] },
}, NameConstraintsTest {
    name: "matching DNS constraint in root",
    roots: [ConstraintsSpec { ok: ["dns:example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"] },
}, NameConstraintsTest {
    name: "matching DNS constraint in intermediate",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec { ok: ["dns:example.com"] }]],
    leaf: LeafSpec { sans: ["dns:example.com"] },
}, NameConstraintsTest {
    name: "leading period only matches subdomains",
    roots: [ConstraintsSpec { ok: ["dns:.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"] },
    expected_error: "\"example.com\" is not permitted",
}, NameConstraintsTest {
    name: "leading period matches subdomains",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec { ok: ["dns:.example.com"] }]],
    leaf: LeafSpec { sans: ["dns:foo.example.com"] },
}, NameConstraintsTest {
    name: "leading period matches multiple levels of subdomains",
    roots: [ConstraintsSpec { ok: ["dns:.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:foo.bar.example.com"] },
}, NameConstraintsTest {
    name: "specifying a permitted list of names does not exclude other name types",
    roots: [ConstraintsSpec { ok: ["dns:.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["ip:10.1.1.1"] },
}, NameConstraintsTest {
    name: "specifying a permitted list of names does not exclude other name types",
    roots: [ConstraintsSpec { ok: ["ip:10.0.0.0/8"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"] },
}, NameConstraintsTest {
    name: "intermediates can try to permit other names, which isn't forbidden if the leaf doesn't mention them",
    roots: [ConstraintsSpec { ok: ["dns:example.com"] }],
    intermediates: [[ConstraintsSpec { ok: ["dns:example.com", "dns:foo.com"] }]],
    leaf: LeafSpec { sans: ["dns:example.com"] },
}, NameConstraintsTest {
    name: "intermediates cannot add permitted names that the root doesn't grant them",
    roots: [ConstraintsSpec { ok: ["dns:example.com"] }],
    intermediates: [[ConstraintsSpec { ok: ["dns:foo.example.com", "dns:foo.com"] }]],
    leaf: LeafSpec { sans: ["dns:foo.com"] },
    expected_error: "\"foo.com\" is not permitted",
}, NameConstraintsTest {
    name: "intermediates can further limit their scope if they wish",
    roots: [ConstraintsSpec { ok: ["dns:.example.com"] }],
    intermediates: [[ConstraintsSpec { ok: ["dns:.bar.example.com"] }]],
    leaf: LeafSpec { sans: ["dns:foo.bar.example.com"] },
}, NameConstraintsTest {
    name: "intermediates can further limit their scope and that limitation is effective",
    roots: [ConstraintsSpec { ok: ["dns:.example.com"] }],
    intermediates: [[ConstraintsSpec { ok: ["dns:.bar.example.com"] }]],
    leaf: LeafSpec { sans: ["dns:foo.notbar.example.com"] },
    expected_error: "\"foo.notbar.example.com\" is not permitted",
}, NameConstraintsTest {
    name: "roots can exclude subtrees and that doesn't affect other names",
    roots: [ConstraintsSpec { bad: ["dns:.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:foo.com"] },
}, NameConstraintsTest {
    name: "roots exclusions are effective",
    roots: [ConstraintsSpec { bad: ["dns:.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:foo.example.com"] },
    expected_error: "\"foo.example.com\" is excluded",
}, NameConstraintsTest {
    name: "intermediates can also exclude names and that doesn't affect other names",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec { bad: ["dns:.example.com"] }]],
    leaf: LeafSpec { sans: ["dns:foo.com"] },
}, NameConstraintsTest {
    name: "intermediate exclusions are effective",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec { bad: ["dns:.example.com"] }]],
    leaf: LeafSpec { sans: ["dns:foo.example.com"] },
    expected_error: "\"foo.example.com\" is excluded",
}, NameConstraintsTest {
    name: "having an exclusion doesn't prohibit other types of names",
    roots: [ConstraintsSpec { bad: ["dns:.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:foo.com", "ip:10.1.1.1"] },
}, NameConstraintsTest {
    name: "IP-based exclusions are permitted and don't affect unrelated IP addresses",
    roots: [ConstraintsSpec { bad: ["ip:10.0.0.0/8"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["ip:192.168.1.1"] },
}, NameConstraintsTest {
    name: "IP-based exclusions are effective",
    roots: [ConstraintsSpec { bad: ["ip:10.0.0.0/8"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["ip:10.0.0.1"] },
    expected_error: "\"10.0.0.1\" is excluded",
}, NameConstraintsTest {
    name: "intermediates can further constrain IP ranges",
    roots: [ConstraintsSpec { bad: ["ip:0.0.0.0/1"] }],
    intermediates: [[ConstraintsSpec { bad: ["ip:11.0.0.0/8"] }]],
    leaf: LeafSpec { sans: ["ip:11.0.0.1"] },
    expected_error: "\"11.0.0.1\" is excluded",
}, NameConstraintsTest {
    name: "multiple intermediates with incompatible constraints",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec { ok: ["dns:.foo.com"] }, ConstraintsSpec { ok: ["dns:.example.com"] }]],
    leaf: LeafSpec { sans: ["dns:foo.example.com"] },
    no_open_ssl: true,
}, NameConstraintsTest {
    name: "multiple intermediates with incompatible constraints swapped",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec { ok: ["dns:.example.com"] }, ConstraintsSpec { ok: ["dns:.foo.com"] }]],
    leaf: LeafSpec { sans: ["dns:foo.example.com"] },
    no_open_ssl: true,
}, NameConstraintsTest {
    name: "multiple roots with incompatible constraints",
    roots: [ConstraintsSpec {}, ConstraintsSpec { ok: ["dns:foo.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"] },
    no_open_ssl: true,
}, NameConstraintsTest {
    name: "multiple roots with incompatible constraints swapped",
    roots: [ConstraintsSpec { ok: ["dns:foo.com"] }, ConstraintsSpec {}],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"] },
    no_open_ssl: true,
}, NameConstraintsTest {
    name: "chain building with multiple intermediates and roots",
    roots: [ConstraintsSpec { ok: ["dns:foo.com"] }, ConstraintsSpec { ok: ["dns:example.com"] }, ConstraintsSpec {}],
    intermediates: [[ConstraintsSpec {}, ConstraintsSpec { ok: ["dns:foo.com"] }], [ConstraintsSpec {}, ConstraintsSpec { ok: ["dns:foo.com"] }]],
    leaf: LeafSpec { sans: ["dns:bar.com"] },
    no_open_ssl: true,
}, NameConstraintsTest {
    name: "chain building fails with no valid path",
    roots: [ConstraintsSpec { ok: ["dns:foo.com"] }, ConstraintsSpec { ok: ["dns:example.com"] }],
    intermediates: [[ConstraintsSpec {}, ConstraintsSpec { ok: ["dns:foo.com"] }], [ConstraintsSpec { ok: ["dns:bar.com"] }, ConstraintsSpec { ok: ["dns:foo.com"] }]],
    leaf: LeafSpec { sans: ["dns:bar.com"] },
    expected_error: "\"bar.com\" is not permitted",
}, NameConstraintsTest {
    name: "unknown name types are unconstrained",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["unknown:"] },
}, NameConstraintsTest {
    name: "unknown name types allowed in constrained chain",
    roots: [ConstraintsSpec { ok: ["dns:foo.com", "dns:.foo.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["unknown:"] },
}, NameConstraintsTest {
    name: "CN is ignored in constrained chain",
    roots: [ConstraintsSpec { ok: ["dns:foo.com", "dns:.foo.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: [], cn: "foo.com" },
}, NameConstraintsTest {
    name: "IPv6 permitted constraint",
    roots: [ConstraintsSpec { ok: ["ip:2000:abcd::/32"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["ip:2000:abcd:1234::"] },
}, NameConstraintsTest {
    name: "IPv6 permitted constraint is effective",
    roots: [ConstraintsSpec { ok: ["ip:2000:abcd::/32"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["ip:2000:1234:abcd::"] },
    expected_error: "\"2000:1234:abcd::\" is not permitted",
}, NameConstraintsTest {
    name: "IPv6 permitted constraint does not affect DNS",
    roots: [ConstraintsSpec { ok: ["ip:2000:abcd::/32"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["ip:2000:abcd::", "dns:foo.com"] },
}, NameConstraintsTest {
    name: "IPv6 excluded constraint",
    roots: [ConstraintsSpec { bad: ["ip:2000:abcd::/32"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["ip:2000:1234::"] },
}, NameConstraintsTest {
    name: "IPv6 excluded constraint is effective",
    roots: [ConstraintsSpec { bad: ["ip:2000:abcd::/32"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["ip:2000:abcd::"] },
    expected_error: "\"2000:abcd::\" is excluded",
}, NameConstraintsTest {
    name: "IPv6 constraint does not permit IPv4",
    roots: [ConstraintsSpec { ok: ["ip:2000:abcd::/32"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["ip:10.0.0.1"] },
    expected_error: "\"10.0.0.1\" is not permitted",
}, NameConstraintsTest {
    name: "IPv4 constraint does not permit IPv6",
    roots: [ConstraintsSpec { ok: ["ip:10.0.0.0/8"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["ip:2000:abcd::"] },
    expected_error: "\"2000:abcd::\" is not permitted",
}, NameConstraintsTest {
    name: "unknown excluded constraint does not affect other names",
    roots: [ConstraintsSpec { bad: ["unknown:"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"] },
}, NameConstraintsTest {
    name: "unknown permitted constraint does not affect other names",
    roots: [ConstraintsSpec { ok: ["unknown:"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"] },
}, NameConstraintsTest {
    name: "exact email constraint",
    roots: [ConstraintsSpec { ok: ["email:foo@example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["email:foo@example.com"] },
}, NameConstraintsTest {
    name: "exact email constraint is effective",
    roots: [ConstraintsSpec { ok: ["email:foo@example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["email:bar@example.com"] },
    expected_error: "\"bar@example.com\" is not permitted",
}, NameConstraintsTest {
    name: "email canonicalization",
    roots: [ConstraintsSpec { ok: ["email:foo@example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["email:\"\\f\\o\\o\"@example.com"] },
    no_open_ssl: true,
}, NameConstraintsTest {
    name: "email host constraint",
    roots: [ConstraintsSpec { ok: ["email:example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["email:foo@example.com"] },
}, NameConstraintsTest {
    name: "email subdomain constraint",
    roots: [ConstraintsSpec { ok: ["email:.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["email:foo@sub.example.com"] },
}, NameConstraintsTest {
    name: "email subdomain constraint does not match parent",
    roots: [ConstraintsSpec { ok: ["email:.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["email:foo@example.com"] },
    expected_error: "\"foo@example.com\" is not permitted",
}, NameConstraintsTest {
    name: "email subdomain constraint matches deeper subdomains",
    roots: [ConstraintsSpec { ok: ["email:.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["email:foo@sub.sub.example.com"] },
}, NameConstraintsTest {
    name: "email local part is case-sensitive",
    roots: [ConstraintsSpec { ok: ["email:foo@example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["email:Foo@example.com"] },
    expected_error: "\"Foo@example.com\" is not permitted",
}, NameConstraintsTest {
    name: "email domain part is case-insensitive",
    roots: [ConstraintsSpec { ok: ["email:foo@EXAMPLE.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["email:foo@example.com"] },
}, NameConstraintsTest {
    name: "DNS domain is case-insensitive",
    roots: [ConstraintsSpec { ok: ["dns:EXAMPLE.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"] },
}, NameConstraintsTest {
    name: "URI constraint covers host",
    roots: [ConstraintsSpec { ok: ["uri:example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["uri:http://example.com/bar", "uri:http://example.com:8080/", "uri:https://example.com/wibble#bar"] },
}, NameConstraintsTest {
    name: "URI with IP is rejected",
    roots: [ConstraintsSpec { ok: ["uri:example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["uri:http://1.2.3.4/"] },
    expected_error: "URI with IP",
}, NameConstraintsTest {
    name: "URI with IP and port is rejected",
    roots: [ConstraintsSpec { ok: ["uri:example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["uri:http://1.2.3.4:43/"] },
    expected_error: "URI with IP",
}, NameConstraintsTest {
    name: "URI with IPv6 is rejected",
    roots: [ConstraintsSpec { ok: ["uri:example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["uri:http://[2006:abcd::1]/"] },
    expected_error: "URI with IP",
}, NameConstraintsTest {
    name: "URI with IPv6 and port is rejected",
    roots: [ConstraintsSpec { ok: ["uri:example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["uri:http://[2006:abcd::1]:16/"] },
    expected_error: "URI with IP",
}, NameConstraintsTest {
    name: "URI permitted constraint is effective",
    roots: [ConstraintsSpec { ok: ["uri:example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["uri:http://bar.com/"] },
    expected_error: "\"http://bar.com/\" is not permitted",
}, NameConstraintsTest {
    name: "URI excluded constraint is effective",
    roots: [ConstraintsSpec { bad: ["uri:foo.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["uri:http://foo.com/"] },
    expected_error: "\"http://foo.com/\" is excluded",
}, NameConstraintsTest {
    name: "URI subdomain constraint",
    roots: [ConstraintsSpec { ok: ["uri:.foo.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["uri:http://www.foo.com/"] },
}, NameConstraintsTest {
    name: "URI constraint not matched by URN",
    roots: [ConstraintsSpec { ok: ["uri:example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["uri:urn:example"] },
    expected_error: "URI with empty host",
}, NameConstraintsTest {
    name: "IPv6 exclusion does not exclude all IPv4",
    roots: [ConstraintsSpec { ok: ["ip:1.2.3.0/24"], bad: ["ip:::0/0"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["ip:1.2.3.4"] },
}, NameConstraintsTest {
    name: "empty EKU in CA means any is ok",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"], ekus: ["serverAuth", "other"] },
}, NameConstraintsTest {
    name: "any EKU means any is ok",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec { ekus: ["any"] }]],
    leaf: LeafSpec { sans: ["dns:example.com"], ekus: ["serverAuth", "other"] },
}, NameConstraintsTest {
    name: "intermediate with enumerated EKUs",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec { ekus: ["email"] }]],
    leaf: LeafSpec { sans: ["dns:example.com"], ekus: ["serverAuth"] },
    expected_error: "incompatible key usage",
}, NameConstraintsTest {
    name: "unknown EKU in leaf",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec { ekus: ["email"] }]],
    leaf: LeafSpec { sans: ["dns:example.com"], ekus: ["other"] },
    requested_ek_us: [EXT_KEY_USAGE_ANY],
}, NameConstraintsTest {
    name: "intermediate cannot add EKUs not in root if leaf uses them",
    roots: [ConstraintsSpec { ekus: ["serverAuth"] }],
    intermediates: [[ConstraintsSpec { ekus: ["serverAuth", "email"] }]],
    leaf: LeafSpec { sans: ["dns:example.com"], ekus: ["serverAuth"] },
}, NameConstraintsTest {
    name: "EKUs in root are effective",
    roots: [ConstraintsSpec { ekus: ["email"] }],
    intermediates: [[ConstraintsSpec { ekus: ["serverAuth"] }]],
    leaf: LeafSpec { sans: ["dns:example.com"], ekus: ["serverAuth"] },
    expected_error: "incompatible key usage",
}, NameConstraintsTest {
    name: "netscapeSGC EKU does not permit server/client auth",
    roots: [ConstraintsSpec {}],
    intermediates: [[ConstraintsSpec { ekus: ["netscapeSGC"] }]],
    leaf: LeafSpec { sans: ["dns:example.com"], ekus: ["serverAuth", "clientAuth"] },
    expected_error: "incompatible key usage",
}, NameConstraintsTest {
    name: "msSGC EKU does not permit server/client auth",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec { ekus: ["msSGC"] }]],
    leaf: LeafSpec { sans: ["dns:example.com"], ekus: ["serverAuth", "clientAuth"] },
    expected_error: "incompatible key usage",
}, NameConstraintsTest {
    name: "empty DNS permitted constraint allows anything",
    roots: [ConstraintsSpec { ok: ["dns:"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"] },
}, NameConstraintsTest {
    name: "empty DNS excluded constraint rejects everything",
    roots: [ConstraintsSpec { bad: ["dns:"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"] },
    expected_error: "\"example.com\" is excluded",
}, NameConstraintsTest {
    name: "empty email permitted constraint allows anything",
    roots: [ConstraintsSpec { ok: ["email:"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["email:foo@example.com"] },
}, NameConstraintsTest {
    name: "empty email excluded constraint rejects everything",
    roots: [ConstraintsSpec { bad: ["email:"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["email:foo@example.com"] },
    expected_error: "\"foo@example.com\" is excluded",
}, NameConstraintsTest {
    name: "empty URI permitted constraint allows anything",
    roots: [ConstraintsSpec { ok: ["uri:"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["uri:https://example.com/test"] },
}, NameConstraintsTest {
    name: "empty URI excluded constraint rejects everything",
    roots: [ConstraintsSpec { bad: ["uri:"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["uri:https://example.com/test"] },
    expected_error: "\"https://example.com/test\" is excluded",
}, NameConstraintsTest {
    name: "serverAuth EKU does not permit clientAuth",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"], ekus: ["serverAuth"] },
    requested_ek_us: [EXT_KEY_USAGE_CLIENT_AUTH],
    expected_error: "incompatible key usage",
}, NameConstraintsTest {
    name: "msSGC EKU does not permit serverAuth",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"], ekus: ["msSGC"] },
    requested_ek_us: [EXT_KEY_USAGE_SERVER_AUTH],
    expected_error: "incompatible key usage",
}, NameConstraintsTest {
    name: "invalid SANs are ignored with no constraints",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:this is invalid", "email:this @ is invalid"] },
}, NameConstraintsTest {
    name: "invalid DNS SAN detected with constraints",
    roots: [ConstraintsSpec { bad: ["uri:"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:this is invalid"] },
    expected_error: "cannot parse dnsName",
}, NameConstraintsTest {
    name: "invalid email SAN detected with constraints",
    roots: [ConstraintsSpec { bad: ["uri:"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["email:this @ is invalid"] },
    expected_error: "cannot parse rfc822Name",
}, NameConstraintsTest {
    name: "any requested EKU is sufficient",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:example.com"], ekus: ["email"] },
    requested_ek_us: [EXT_KEY_USAGE_CLIENT_AUTH, EXT_KEY_USAGE_EMAIL_PROTECTION],
}, NameConstraintsTest {
    name: "unrequested EKUs not required to be nested",
    roots: ([ConstraintsSpec])::with_length(1),
    intermediates: [[ConstraintsSpec { ekus: ["serverAuth"] }]],
    leaf: LeafSpec { sans: ["dns:example.com"], ekus: ["email", "serverAuth"] },
}, NameConstraintsTest {
    name: "empty leaf is accepted in constrained chain",
    roots: [ConstraintsSpec { ok: ["dns:foo.com", "dns:.foo.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: [] },
}, NameConstraintsTest {
    name: "no SANs and non-hostname CN is accepted in constrained chain",
    roots: [ConstraintsSpec { ok: ["dns:foo.com", "dns:.foo.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: [], cn: "foo.bar" },
}, NameConstraintsTest {
    name: "constraints don't apply to CN",
    roots: [ConstraintsSpec { ok: ["dns:foo.com", "dns:.foo.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:foo.com"], cn: "foo.bar" },
}, NameConstraintsTest {
    name: "DNS SAN cannot use leading period form",
    roots: [ConstraintsSpec { ok: ["dns:example.com"] }],
    leaf: LeafSpec { sans: ["dns:.example.com"] },
    expected_error: "cannot parse dnsName \".example.com\"",
}, NameConstraintsTest {
    name: "URI with IPv6 and zone is rejected",
    roots: [ConstraintsSpec { ok: ["uri:example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["uri:http://[2006:abcd::1%25.example.com]:16/"] },
    expected_error: "URI with IP",
}, NameConstraintsTest {
    name: "intermediate can narrow permitted dns scope",
    roots: [ConstraintsSpec { ok: ["dns:"] }],
    intermediates: [[ConstraintsSpec { ok: ["dns:example.com"] }]],
    leaf: LeafSpec { sans: ["dns:test.com"] },
    expected_error: "\"test.com\" is not permitted",
}, NameConstraintsTest {
    name: "intermediate cannot narrow excluded dns scope",
    roots: [ConstraintsSpec { bad: ["dns:"] }],
    intermediates: [[ConstraintsSpec { bad: ["dns:example.com"] }]],
    leaf: LeafSpec { sans: ["dns:test.com"] },
    expected_error: "\"test.com\" is excluded by constraint \"\"",
}, NameConstraintsTest {
    name: "intermediate can narrow excluded dns scope",
    roots: [ConstraintsSpec { bad: ["dns:example.com"] }],
    intermediates: [[ConstraintsSpec { bad: ["dns:"] }]],
    leaf: LeafSpec { sans: ["dns:test.com"] },
    expected_error: "\"test.com\" is excluded by constraint \"\"",
}, NameConstraintsTest {
    name: "permitted dns constraint is not a prefix match",
    roots: [ConstraintsSpec { ok: ["dns:example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:testexample.com"] },
    expected_error: "\"testexample.com\" is not permitted",
}, NameConstraintsTest {
    name: "subdomain constraint does not allow wildcard",
    roots: [ConstraintsSpec { ok: ["dns:a.com", "dns:foo.example.com", "dns:z.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:*.example.com"] },
    expected_error: "\"*.example.com\" is not permitted",
}, NameConstraintsTest {
    name: "excluded dns constraint is not a prefix match",
    roots: [ConstraintsSpec { bad: ["dns:example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:testexample.com"] },
}, NameConstraintsTest {
    name: "excluded email constraint, multiple email with matching local portion",
    roots: [ConstraintsSpec { bad: ["email:a@example.com", "email:a@test.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["email:a@example.com"] },
    expected_error: "\"a@example.com\" is excluded by constraint \"a@example.com\"",
}, NameConstraintsTest {
    name: "email_case_check",
    roots: [ConstraintsSpec { ok: ["email:a@example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["email:a@ExAmple.com"] },
}, NameConstraintsTest { name: "excluded constraint, empty DNS san", roots: [ConstraintsSpec { bad: ["dns:example.com"] }], leaf: LeafSpec { sans: ["dns:"] } }, NameConstraintsTest {
    name: "subdomain excluded constraints preclude outer wildcard names",
    roots: [ConstraintsSpec { bad: ["dns:foo.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:*.example.com"] },
    expected_error: "\"*.example.com\" is excluded by constraint \"foo.example.com\"",
}, NameConstraintsTest {
    name: "subdomain excluded constraints do not preclude far outer wildcard names",
    roots: [ConstraintsSpec { bad: ["dns:foo.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:*.com"] },
}, NameConstraintsTest {
    name: "subdomain excluded constraints preclude inner wildcard names",
    roots: [ConstraintsSpec { bad: ["dns:foo.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:*.foo.example.com"] },
    expected_error: "\"*.foo.example.com\" is excluded by constraint \"foo.example.com\"",
}, NameConstraintsTest {
    name: "subdomain excluded constraints preclude far inner wildcard names",
    roots: [ConstraintsSpec { bad: ["dns:foo.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:*.bar.foo.example.com"] },
    expected_error: "\"*.bar.foo.example.com\" is excluded by constraint \"foo.example.com\"",
}, NameConstraintsTest {
    name: "outer wildcard names are not matched by subdomain permitted constraints",
    roots: [ConstraintsSpec { ok: ["dns:foo.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:*.example.com"] },
    expected_error: "\"*.example.com\" is not permitted",
}, NameConstraintsTest {
    name: "far outer wildcard names are not matched by subdomain permitted constraints",
    roots: [ConstraintsSpec { ok: ["dns:foo.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:*.com"] },
    expected_error: "\"*.com\" is not permitted",
}, NameConstraintsTest {
    name: "inner wildcard names are matched by subdomain permitted constraints",
    roots: [ConstraintsSpec { ok: ["dns:foo.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:*.foo.example.com"] },
}, NameConstraintsTest {
    name: "far inner wildcard names are matched by subdomain permitted constraints",
    roots: [ConstraintsSpec { ok: ["dns:foo.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:*.bar.foo.example.com"] },
}, NameConstraintsTest {
    name: "cross include should not match",
    roots: [ConstraintsSpec { ok: ["dns:foo.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:*.bar.example.com"] },
    expected_error: "\"*.bar.example.com\" is not permitted by any constraint",
}, NameConstraintsTest {
    name: "cross exclude should not match",
    roots: [ConstraintsSpec { bad: ["dns:foo.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:*.bar.example.com"] },
}, NameConstraintsTest {
    name: "subdomain exclusion blocks uppercase wildcard",
    roots: [ConstraintsSpec { bad: ["dns:sub.example.com"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:*.EXAMPLE.COM"] },
    expected_error: "\"*.EXAMPLE.COM\" is excluded by constraint \"sub.example.com\"",
}, NameConstraintsTest {
    name: "uppercase subdomain exclusion blocks lowercase wildcard",
    roots: [ConstraintsSpec { bad: ["dns:SUB.EXAMPLE.COM"] }],
    intermediates: [[ConstraintsSpec {}]],
    leaf: LeafSpec { sans: ["dns:*.example.com"] },
    expected_error: "\"*.example.com\" is excluded by constraint \"sub.example.com\"",
}]

function make_constraints_ca_cert(constraints: ConstraintsSpec, name: string, mutable key: &ecdsa::PrivateKey, mutable parent: &Certificate, parent_key: &ecdsa::PrivateKey) -> (&Certificate, Error) {
    let serial_bytes: [byte; 16] = ([byte; 16])::zero()
    rand::read(serial_bytes[..])
    let template = &Certificate {
        serial_number: (&big::Int {}).set_bytes(serial_bytes[..]),
        subject: pkix::Name { common_name: name },
        not_before: time::unix(1000, 0),
        not_after: time::unix(2000, 0),
        key_usage: KEY_USAGE_CERT_SIGN,
        basic_constraints_valid: true,
        is_ca: true,
    }
    {
        let err = add_constraints_to_template(constraints, template)
        if err != nil {
            return (nil, err)
        }
    }
    if parent == nil {
        parent = template
    }
    let (der_bytes, mutable err) = create_certificate(rand::reader, template, parent, &key.public_key, parent_key)
    if err != nil {
        return (nil, err)
    }
    let mutable ca_cert: &Certificate = nil
    (ca_cert, err) = parse_certificate(der_bytes)
    if err != nil {
        return (nil, err)
    }
    return (ca_cert, nil)
}

function make_constraints_leaf_cert(leaf: LeafSpec, mutable key: &ecdsa::PrivateKey, mutable parent: &Certificate, parent_key: &ecdsa::PrivateKey) -> (&Certificate, Error) {
    let serial_bytes: [byte; 16] = ([byte; 16])::zero()
    rand::read(serial_bytes[..])
    let mutable template = &Certificate {
        serial_number: (&big::Int {}).set_bytes(serial_bytes[..]),
        subject: pkix::Name { organizational_unit: ["Leaf"], common_name: leaf.cn },
        not_before: time::unix(1000, 0),
        not_after: time::unix(2000, 0),
        key_usage: KEY_USAGE_DIGITAL_SIGNATURE,
        basic_constraints_valid: true,
        is_ca: false,
    }
    for name in leaf.sans {
        when {
            strings::has_prefix(name, "dns:") => {
                template.dns_names = template.dns_names.appending(name[4..])
            }
            strings::has_prefix(name, "ip:") => {
                let ip = net::parse_ip(name[3..])
                if ip == nil {
                    return (nil, fmt::errorf("cannot parse IP %q", name[3..]))
                }
                template.ip_addresses = template.ip_addresses.appending(ip)
            }
            strings::has_prefix(name, "invalidip:") => {
                let (ip_bytes, err) = hex::decode_string(name[10..])
                if err != nil {
                    return (nil, fmt::errorf("cannot parse invalid IP: %s", err))
                }
                template.ip_addresses = template.ip_addresses.appending(ip_bytes as net::IP)
            }
            strings::has_prefix(name, "email:") => {
                template.email_addresses = template.email_addresses.appending(name[6..])
            }
            strings::has_prefix(name, "uri:") => {
                let (uri, err) = url::parse(name[4..])
                if err != nil {
                    return (nil, fmt::errorf("cannot parse URI %q: %s", name[4..], err))
                }
                template.ur_is = template.ur_is.appending(uri)
            }
            strings::has_prefix(name, "unknown:") => {
                if leaf.sans.length() != 1 {
                    panic("when using unknown name types, it must be the sole name")
                }
                template.extra_extensions = template.extra_extensions.appending(pkix::Extension { id: [2, 5, 29, 17], value: [0x30, 3, 9, 1, 1] })
            }
            _ => {
                return (nil, fmt::errorf("unknown name type %q", name))
            }
        }
    }
    let mutable err: Error = nil
    {
        (template.ext_key_usage, template.unknown_ext_key_usage, err) = parse_ek_us(leaf.ekus)
        if err != nil {
            return (nil, err)
        }
    }
    if parent == nil {
        parent = template
    }
    let mutable der_bytes: [byte] = nil
    (der_bytes, err) = create_certificate(rand::reader, template, parent, &key.public_key, parent_key)
    if err != nil {
        return (nil, err)
    }
    return parse_certificate(der_bytes)
}

function custom_constraints_extension(type_num: integer, constraint: [byte], is_excluded: boolean) -> pkix::Extension {
    let append_constraint = function(mutable contents: [byte], tag: uint8) -> [byte] {
        contents = contents.appending(tag | 32 | 0x80)
        contents = contents.appending((4 + constraint.length()) as byte)
        contents = contents.appending(0x30)
        contents = contents.appending((2 + constraint.length()) as byte)
        contents = contents.appending(type_num as byte)
        contents = contents.appending(constraint.length() as byte)
        return contents.extend(constraint)
    }
    let mutable contents: [byte] = nil
    if not is_excluded {
        contents = append_constraint(contents, 0)
    } else {
        contents = append_constraint(contents, 1)
    }
    let mutable value: [byte] = nil
    value = value.appending(0x30)
    value = value.appending(contents.length() as byte)
    value = value.extend(contents)
    return pkix::Extension { id: [2, 5, 29, 30], value: value }
}

function add_constraints_to_template(constraints: ConstraintsSpec, mutable template: &Certificate) -> Error {
    let parse = function(constraints: [string]) -> ([string], [&net::IPNet], [string], [string], Error) {
        let mutable dns_names: [string] = nil
        let mutable ips: [&net::IPNet] = nil
        let mutable email_addrs: [string] = nil
        let mutable uri_domains: [string] = nil
        let err: Error = nil
        for constraint in constraints {
            when {
                strings::has_prefix(constraint, "dns:") => {
                    dns_names = dns_names.appending(constraint[4..])
                }
                strings::has_prefix(constraint, "ip:") => {
                    let (_, ip_net, err) = net::parse_cidr(constraint[3..])
                    if err != nil {
                        return (nil, nil, nil, nil, err)
                    }
                    ips = ips.appending(ip_net)
                }
                strings::has_prefix(constraint, "email:") => {
                    email_addrs = email_addrs.appending(constraint[6..])
                }
                strings::has_prefix(constraint, "uri:") => {
                    uri_domains = uri_domains.appending(constraint[4..])
                }
                _ => {
                    return (nil, nil, nil, nil, fmt::errorf("unknown constraint %q", constraint))
                }
            }
        }
        return (dns_names, ips, email_addrs, uri_domains, err)
    }
    let handle_special_constraint = function(constraint: string, is_excluded: boolean) -> boolean {
        when {
            constraint == "unknown:" => {
                template.extra_extensions = template.extra_extensions.appending(custom_constraints_extension(9, [1], is_excluded))
            }
            _ => {
                return false
            }
        }
        return true
    }
    if constraints.ok.length() == 1 and constraints.bad.length() == 0 {
        if handle_special_constraint(constraints.ok[0], false) {
            return nil
        }
    }
    if constraints.bad.length() == 1 and constraints.ok.length() == 0 {
        if handle_special_constraint(constraints.bad[0], true) {
            return nil
        }
    }
    let mutable err: Error = nil
    (template.permitted_dns_domains, template.permitted_ip_ranges, template.permitted_email_addresses, template.permitted_uri_domains, err) = parse(constraints.ok)
    if err != nil {
        return err
    }
    (template.excluded_dns_domains, template.excluded_ip_ranges, template.excluded_email_addresses, template.excluded_uri_domains, err) = parse(constraints.bad)
    if err != nil {
        return err
    }
    {
        (template.ext_key_usage, template.unknown_ext_key_usage, err) = parse_ek_us(constraints.ekus)
        if err != nil {
            return err
        }
    }
    return nil
}

function parse_ek_us(eku_strs: [string]) -> ([ExtKeyUsage], [asn1::ObjectIdentifier], Error) {
    let mutable ekus: [ExtKeyUsage] = nil
    let mutable unknowns: [asn1::ObjectIdentifier] = nil
    let err: Error = nil
    for s in eku_strs {
        when s is {
            "serverAuth" => {
                ekus = ekus.appending(EXT_KEY_USAGE_SERVER_AUTH)
            }
            "clientAuth" => {
                ekus = ekus.appending(EXT_KEY_USAGE_CLIENT_AUTH)
            }
            "email" => {
                ekus = ekus.appending(EXT_KEY_USAGE_EMAIL_PROTECTION)
            }
            "netscapeSGC" => {
                ekus = ekus.appending(EXT_KEY_USAGE_NETSCAPE_SERVER_GATED_CRYPTO)
            }
            "msSGC" => {
                ekus = ekus.appending(EXT_KEY_USAGE_MICROSOFT_SERVER_GATED_CRYPTO)
            }
            "any" => {
                ekus = ekus.appending(EXT_KEY_USAGE_ANY)
            }
            "other" => {
                unknowns = unknowns.appending([2, 4, 1, 2, 3])
            }
            _ => {
                return (nil, nil, fmt::errorf("unknown EKU %q", s))
            }
        }
    }
    return (ekus, unknowns, err)
}

export function test_constraint_cases(mutable t: &testing::T) {
    let mutable private_keys = sync::Pool { new: function() -> any {
        let (priv, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
        if err != nil {
            panic(err)
        }
        return priv
    } }
    for (i, test) in name_constraints_tests {
        t.run(test.name, function(mutable t: &testing::T) {
            let mutable root_pool = new_cert_pool()
            let root_key = assert_as<&ecdsa::PrivateKey>(private_keys.get())
            let root_name = "Root " + strconv::itoa(i)
            let mutable keys: [&ecdsa::PrivateKey] = [root_key]
            let mutable parent: &Certificate = nil
            let mutable parent_key = root_key
            for root in test.roots {
                let (root_cert, err) = make_constraints_ca_cert(root, root_name, root_key, nil, root_key)
                if err != nil {
                    t.common.fatalf("failed to create root: %s", err)
                }
                parent = root_cert
                root_pool.add_cert(root_cert)
            }
            let mutable intermediate_pool = new_cert_pool()
            for (level, intermediates) in test.intermediates {
                let level_key = assert_as<&ecdsa::PrivateKey>(private_keys.get())
                keys = keys.appending(level_key)
                let level_name = "Intermediate level " + strconv::itoa(level)
                let mutable last: &Certificate = nil
                for intermediate in intermediates {
                    let (ca_cert, err) = make_constraints_ca_cert(intermediate, level_name, level_key, parent, parent_key)
                    if err != nil {
                        t.common.fatalf("failed to create %q: %s", level_name, err)
                    }
                    last = ca_cert
                    intermediate_pool.add_cert(ca_cert)
                }
                parent = last
                parent_key = level_key
            }
            let leaf_key = assert_as<&ecdsa::PrivateKey>(private_keys.get())
            keys = keys.appending(leaf_key)
            let (mutable leaf_cert, mutable err) = make_constraints_leaf_cert(test.leaf, leaf_key, parent, parent_key)
            if err != nil {
                t.common.fatalf("cannot create leaf: %s", err)
            }
            if not test.no_open_ssl and TEST_NAME_CONSTRAINTS_AGAINST_OPEN_SSL and test.leaf.cn == "" {
                let (output, err) = test_chain_against_open_ssl(t, leaf_cert, intermediate_pool, root_pool)
                if err == nil and test.expected_error.length() > 0 {
                    t.common.error("unexpectedly succeeded against OpenSSL")
                    if DEBUG_OPEN_SSL_FAILURE {
                        return
                    }
                }
                if err != nil {
                    {
                        let (_, ok) = try_as<&exec::ExitError>(err)
                        if not ok {
                            t.common.errorf("OpenSSL failed to run: %s", err)
                        } else if test.expected_error.length() == 0 {
                            t.common.errorf("OpenSSL unexpectedly failed: %v", output)
                            if DEBUG_OPEN_SSL_FAILURE {
                                return
                            }
                        }
                    }
                }
            }
            let verify_opts = VerifyOptions {
                roots: root_pool,
                intermediates: intermediate_pool,
                current_time: time::unix(1500, 0),
                key_usages: test.requested_ek_us,
            }
            (_, err) = leaf_cert.verify(verify_opts)
            let mutable log_info = false
            if test.expected_error.length() == 0 {
                if err != nil {
                    t.common.errorf("unexpected failure: %s", err)
                } else {
                    log_info = false
                }
            } else {
                if err == nil {
                    t.common.error("unexpected success")
                } else if not strings::contains(err.error(), test.expected_error) {
                    t.common.errorf("expected error containing %q, but got: %s", test.expected_error, err)
                } else {
                    log_info = false
                }
            }
            if log_info {
                let cert_as_pem = function(cert: &Certificate) -> string {
                    let mutable buf = bytes::Buffer {}
                    pem::encode(&buf, &pem::Block { type: "CERTIFICATE", bytes: cert.raw })
                    return buf.string()
                }
                t.common.errorf("root:\n%s", cert_as_pem(root_pool.must_cert(t, 0)))
                {
                    let intermediates = all_certs(t, intermediate_pool)
                    if intermediates.length() > 0 {
                        for (ii, intermediate) in intermediates {
                            t.common.errorf("intermediate %d:\n%s", ii, cert_as_pem(intermediate))
                        }
                    }
                }
                t.common.errorf("leaf:\n%s", cert_as_pem(leaf_cert))
            }
            for key in keys {
                private_keys.put(key)
            }
        })
    }
}

export function test_name_constraint_ip_non_zero_host_bits(mutable t: &testing::T) {
    let (mutable root_key, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable leaf_key: &ecdsa::PrivateKey = nil
    (leaf_key, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    let subtree = function(b: [byte]...) -> [byte] {
        let gn = [0x87, b.length() as byte].extend(b)
        return [0x30, gn.length() as byte].extend(gn)
    }
    let mutable subtrees: [byte] = nil
    subtrees = subtrees.extend(subtree(10, 0, 0, 0, 255, 255, 255, 252))
    subtrees = subtrees.extend(subtree(10, 10, 10, 10, 255, 255, 0, 0))
    let excluded = [0xa1, subtrees.length() as byte].extend(subtrees)
    let nc_value = [0x30, excluded.length() as byte].extend(excluded)
    let serial: [byte; 16] = ([byte; 16])::zero()
    rand::read(serial[..])
    let root_tmpl = &Certificate {
        serial_number: (&big::Int {}).set_bytes(serial[..]),
        subject: pkix::Name { common_name: "Root" },
        not_before: time::unix(1000, 0),
        not_after: time::unix(2000, 0),
        key_usage: KEY_USAGE_CERT_SIGN,
        basic_constraints_valid: true,
        is_ca: true,
        extra_extensions: [pkix::Extension { id: [2, 5, 29, 30], critical: true, value: nc_value }],
    }
    let mutable root_der: [byte] = nil
    (root_der, err) = create_certificate(rand::reader, root_tmpl, root_tmpl, &root_key.public_key, root_key)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable root: &Certificate = nil
    (root, err) = parse_certificate(root_der)
    if err != nil {
        t.common.fatal(err)
    }
    if root.excluded_ip_ranges.length() != 2 {
        t.common.fatalf("got %d excluded IP ranges, want 2", root.excluded_ip_ranges.length())
    }
    {
        let got = root.excluded_ip_ranges[1].ip
        if not got.equal([10, 10, 10, 10]) {
            t.common.errorf("excluded range IP = %v, want 10.10.10.10", got)
        }
    }
    let mutable leaf: &Certificate = nil
    (leaf, err) = make_constraints_leaf_cert(LeafSpec { sans: ["ip:10.10.0.1"] }, leaf_key, root, root_key)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable roots = new_cert_pool()
    roots.add_cert(root)
    {
        let (_, err) = leaf.verify(VerifyOptions { roots: roots, current_time: time::unix(1500, 0) })
        if err == nil {
            t.common.error("leaf with IP SAN inside excluded range was accepted")
        } else if not strings::contains(err.error(), "excluded by constraint") {
            t.common.errorf("got error %q, want excluded-by-constraint", err)
        }
    }
}

function write_pe_ms_to_temp_file(certs: [&Certificate]) -> &os::File {
    let (file, err) = os::create_temp("", "name_constraints_test")
    if err != nil {
        panic("cannot create tempfile")
    }
    let mutable pem_block = &pem::Block { type: "CERTIFICATE" }
    for cert in certs {
        pem_block.bytes = cert.raw
        pem::encode(file, pem_block)
    }
    return file
}

function test_chain_against_open_ssl(t: &testing::T, leaf: &Certificate, mutable intermediates: &CertPool, roots: &CertPool) -> (string, Error) {
    let mutable args = ["verify", "-no_check_time"]
    let mutable roots_file = write_pe_ms_to_temp_file(all_certs(t, roots))
    if DEBUG_OPEN_SSL_FAILURE {
        println("roots file:", roots_file.name())
    } else {
        defer os::remove(roots_file.name())
    }
    args = args.appending_all(["-CAfile", roots_file.name()])
    if intermediates.len() > 0 {
        let mutable intermediates_file = write_pe_ms_to_temp_file(all_certs(t, intermediates))
        if DEBUG_OPEN_SSL_FAILURE {
            println("intermediates file:", intermediates_file.name())
        } else {
            defer os::remove(intermediates_file.name())
        }
        args = args.appending_all(["-untrusted", intermediates_file.name()])
    }
    let mutable leaf_file = write_pe_ms_to_temp_file([leaf])
    if DEBUG_OPEN_SSL_FAILURE {
        println("leaf file:", leaf_file.name())
    } else {
        defer os::remove(leaf_file.name())
    }
    args = args.appending(leaf_file.name())
    let mutable cmd = testenv::command(t, "openssl", args...)
    let (out, err) = cmd.combined_output()
    return (out as string, err)
}

let rfc2821_tests: [struct { in: string, local_part: string, domain: string }] = [
    struct { in: string, local_part: string, domain: string } { in: "foo@example.com", local_part: "foo", domain: "example.com" },
    struct { in: string, local_part: string, domain: string } { in: "@example.com", local_part: "", domain: "" },
    struct { in: string, local_part: string, domain: string } { in: "\"@example.com", local_part: "", domain: "" },
    struct { in: string, local_part: string, domain: string } { in: "\"\"@example.com", local_part: "", domain: "example.com" },
    struct { in: string, local_part: string, domain: string } { in: "\"a\"@example.com", local_part: "a", domain: "example.com" },
    struct { in: string, local_part: string, domain: string } { in: "\"\\a\"@example.com", local_part: "a", domain: "example.com" },
    struct { in: string, local_part: string, domain: string } { in: "a\"@example.com", local_part: "", domain: "" },
    struct { in: string, local_part: string, domain: string } { in: "foo..bar@example.com", local_part: "", domain: "" },
    struct { in: string, local_part: string, domain: string } { in: ".foo.bar@example.com", local_part: "", domain: "" },
    struct { in: string, local_part: string, domain: string } { in: "foo.bar.@example.com", local_part: "", domain: "" },
    struct { in: string, local_part: string, domain: string } { in: "|{}?'@example.com", local_part: "|{}?'", domain: "example.com" },
    struct { in: string, local_part: string, domain: string } { in: "a@b@c.com", local_part: "", domain: "" },
    struct { in: string, local_part: string, domain: string } { in: "Abc\\@def@example.com", local_part: "Abc@def", domain: "example.com" },
    struct { in: string, local_part: string, domain: string } { in: "Fred\\ Bloggs@example.com", local_part: "Fred Bloggs", domain: "example.com" },
    struct { in: string, local_part: string, domain: string } { in: "Joe.\\\\Blow@example.com", local_part: "Joe.\\Blow", domain: "example.com" },
    struct { in: string, local_part: string, domain: string } { in: "\"Abc@def\"@example.com", local_part: "Abc@def", domain: "example.com" },
    struct { in: string, local_part: string, domain: string } { in: "\"Fred Bloggs\"@example.com", local_part: "Fred Bloggs", domain: "example.com" },
    struct { in: string, local_part: string, domain: string } { in: "customer/department=shipping@example.com", local_part: "customer/department=shipping", domain: "example.com" },
    struct { in: string, local_part: string, domain: string } { in: "$A12345@example.com", local_part: "$A12345", domain: "example.com" },
    struct { in: string, local_part: string, domain: string } { in: "!def!xyz%abc@example.com", local_part: "!def!xyz%abc", domain: "example.com" },
    struct { in: string, local_part: string, domain: string } { in: "_somename@example.com", local_part: "_somename", domain: "example.com" }
]

export function test_rfc2821_parsing(mutable t: &testing::T) {
    for (i, test) in rfc2821_tests {
        let (mailbox, ok) = parse_rfc2821_mailbox(test.in)
        let expected_failure = test.local_part.length() == 0 and test.domain.length() == 0
        if ok and expected_failure {
            t.common.errorf("#%d: %q unexpectedly parsed as (%q, %q)", i, test.in, mailbox.local, mailbox.domain)
            continue
        }
        if not ok and not expected_failure {
            t.common.errorf("#%d: unexpected failure for %q", i, test.in)
            continue
        }
        if not ok {
            continue
        }
        if mailbox.local != test.local_part or mailbox.domain != test.domain {
            t.common.errorf("#%d: %q parsed as (%q, %q), but wanted (%q, %q)", i, test.in, mailbox.local, mailbox.domain, test.local_part, test.domain)
        }
    }
}

export function test_bad_names_in_constraints(mutable t: &testing::T) {
    let constraint_parse_error = function(err: Error) -> boolean {
        let str = err.error()
        return strings::contains(str, "failed to parse ") and strings::contains(str, "constraint")
    }
    let encoding_error = function(err: Error) -> boolean {
        return strings::contains(err.error(), "cannot be encoded as an IA5String")
    }
    let bad_names: [struct { name: string, matcher: (Error) -> boolean }] = [
        struct { name: string, matcher: (Error) -> boolean } { name: "dns:foo.com.", matcher: constraint_parse_error },
        struct { name: string, matcher: (Error) -> boolean } { name: "email:abc@foo.com.", matcher: constraint_parse_error },
        struct { name: string, matcher: (Error) -> boolean } { name: "email:foo.com.", matcher: constraint_parse_error },
        struct { name: string, matcher: (Error) -> boolean } { name: "uri:example.com.", matcher: constraint_parse_error },
        struct { name: string, matcher: (Error) -> boolean } { name: "uri:1.2.3.4", matcher: constraint_parse_error },
        struct { name: string, matcher: (Error) -> boolean } { name: "uri:ffff::1", matcher: constraint_parse_error },
        struct { name: string, matcher: (Error) -> boolean } { name: "dns:not–hyphen.com", matcher: encoding_error },
        struct { name: string, matcher: (Error) -> boolean } { name: "email:foo@not–hyphen.com", matcher: encoding_error },
        struct { name: string, matcher: (Error) -> boolean } { name: "uri:not–hyphen.com", matcher: encoding_error }
    ]
    let (priv, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        panic(err)
    }
    for test in bad_names {
        let (_, err) = make_constraints_ca_cert(ConstraintsSpec { ok: [test.name] }, "TestAbsoluteNamesInConstraints", priv, nil, priv)
        if err == nil {
            t.common.errorf("bad name %q unexpectedly accepted in name constraint", test.name)
            continue
        } else {
            if not test.matcher(err) {
                t.common.errorf("bad name %q triggered unrecognised error: %s", test.name, err)
            }
        }
    }
}

export function test_bad_names_in_sa_ns(mutable t: &testing::T) {
    let bad_names = ["uri:https://example.com./dsf", "invalidip:0102", "invalidip:0102030405"]
    let (priv, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        panic(err)
    }
    for bad_name in bad_names {
        let (_, err) = make_constraints_leaf_cert(LeafSpec { sans: [bad_name] }, priv, nil, priv)
        if err == nil {
            t.common.errorf("bad name %q unexpectedly accepted in SAN", bad_name)
            continue
        }
        {
            let str = err.error()
            if not strings::contains(str, "cannot parse ") {
                t.common.errorf("bad name %q triggered unrecognised error: %s", bad_name, str)
            }
        }
    }
}
