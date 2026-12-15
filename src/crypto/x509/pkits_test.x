// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/crypto/x509/pkits_test.x
module x509

import encoding.json
import os
import path.filepath
import slices
import testing

let nist_test_policies: {string: OID} = {
    "anyPolicy": any_policy_oid,
    "NIST-test-policy-1": must_new_oid_from_ints([2, 16, 840, 1, 101, 3, 2, 1, 48, 1]),
    "NIST-test-policy-2": must_new_oid_from_ints([2, 16, 840, 1, 101, 3, 2, 1, 48, 2]),
    "NIST-test-policy-3": must_new_oid_from_ints([2, 16, 840, 1, 101, 3, 2, 1, 48, 3]),
    "NIST-test-policy-6": must_new_oid_from_ints([2, 16, 840, 1, 101, 3, 2, 1, 48, 6]),
}

export function test_nistpkits_policy(mutable t: &testing::T) {
    let cert_dir = "testdata/nist-pkits/certs"
    let mutable testcases: [struct { export name: string `json:"Name"`, export cert_path: [string] `json:"CertPath"`, export initial_policy_set: [string] `json:"InitialPolicySet"`, export initial_policy_mapping_inhibit: boolean `json:"InitialPolicyMappingInhibit"`, export initial_explicit_policy: boolean `json:"InitialExplicitPolicy"`, export initial_any_policy_inhibit: boolean `json:"InitialAnyPolicyInhibit"`, export should_validate: boolean `json:"ShouldValidate"`, export skipped: boolean `json:"Skipped"` }] = nil
    let (b, err) = os::read_file("testdata/nist-pkits/vectors.json")
    if err != nil {
        t.fatal(err)
    }
    {
        let err = json::unmarshal(b, &testcases)
        if err != nil {
            t.fatal(err)
        }
    }
    let policy_tests: {string: boolean} = {
        "4.8.1 All Certificates Same Policy Test1 (Subpart 1)": true,
        "4.8.1 All Certificates Same Policy Test1 (Subpart 2)": true,
        "4.8.1 All Certificates Same Policy Test1 (Subpart 3)": true,
        "4.8.1 All Certificates Same Policy Test1 (Subpart 4)": true,
        "4.8.2 All Certificates No Policies Test2 (Subpart 1)": true,
        "4.8.2 All Certificates No Policies Test2 (Subpart 2)": true,
        "4.8.3 Different Policies Test3 (Subpart 1)": true,
        "4.8.3 Different Policies Test3 (Subpart 2)": true,
        "4.8.3 Different Policies Test3 (Subpart 3)": true,
        "4.8.4 Different Policies Test4": true,
        "4.8.5 Different Policies Test5": true,
        "4.8.6 Overlapping Policies Test6 (Subpart 1)": true,
        "4.8.6 Overlapping Policies Test6 (Subpart 2)": true,
        "4.8.6 Overlapping Policies Test6 (Subpart 3)": true,
        "4.8.7 Different Policies Test7": true,
        "4.8.8 Different Policies Test8": true,
        "4.8.9 Different Policies Test9": true,
        "4.8.10 All Certificates Same Policies Test10 (Subpart 1)": true,
        "4.8.10 All Certificates Same Policies Test10 (Subpart 2)": true,
        "4.8.10 All Certificates Same Policies Test10 (Subpart 3)": true,
        "4.8.11 All Certificates AnyPolicy Test11 (Subpart 1)": true,
        "4.8.11 All Certificates AnyPolicy Test11 (Subpart 2)": true,
        "4.8.12 Different Policies Test12": true,
        "4.8.13 All Certificates Same Policies Test13 (Subpart 1)": true,
        "4.8.13 All Certificates Same Policies Test13 (Subpart 2)": true,
        "4.8.13 All Certificates Same Policies Test13 (Subpart 3)": true,
        "4.8.14 AnyPolicy Test14 (Subpart 1)": true,
        "4.8.14 AnyPolicy Test14 (Subpart 2)": true,
        "4.8.15 User Notice Qualifier Test15": true,
        "4.8.16 User Notice Qualifier Test16": true,
        "4.8.17 User Notice Qualifier Test17": true,
        "4.8.18 User Notice Qualifier Test18 (Subpart 1)": true,
        "4.8.18 User Notice Qualifier Test18 (Subpart 2)": true,
        "4.8.19 User Notice Qualifier Test19": true,
        "4.8.20 CPS Pointer Qualifier Test20": true,
        "4.9.1 Valid RequireExplicitPolicy Test1": true,
        "4.9.2 Valid RequireExplicitPolicy Test2": true,
        "4.9.3 Invalid RequireExplicitPolicy Test3": true,
        "4.9.4 Valid RequireExplicitPolicy Test4": true,
        "4.9.5 Invalid RequireExplicitPolicy Test5": true,
        "4.9.6 Valid Self-Issued requireExplicitPolicy Test6": true,
        "4.9.7 Invalid Self-Issued requireExplicitPolicy Test7": true,
        "4.9.8 Invalid Self-Issued requireExplicitPolicy Test8": true,
        "4.10.1.1 Valid Policy Mapping Test1 (Subpart 1)": true,
        "4.10.1.2 Valid Policy Mapping Test1 (Subpart 2)": true,
        "4.10.1.3 Valid Policy Mapping Test1 (Subpart 3)": true,
        "4.10.2 Invalid Policy Mapping Test2 (Subpart 1)": true,
        "4.10.2 Invalid Policy Mapping Test2 (Subpart 2)": true,
        "4.10.3 Valid Policy Mapping Test3 (Subpart 1)": true,
        "4.10.3 Valid Policy Mapping Test3 (Subpart 2)": true,
        "4.10.4 Invalid Policy Mapping Test4": true,
        "4.10.5 Valid Policy Mapping Test5 (Subpart 1)": true,
        "4.10.5 Valid Policy Mapping Test5 (Subpart 2)": true,
        "4.10.6 Valid Policy Mapping Test6 (Subpart 1)": true,
        "4.10.6 Valid Policy Mapping Test6 (Subpart 2)": true,
        "4.10.7 Invalid Mapping From anyPolicy Test7": true,
        "4.10.8 Invalid Mapping To anyPolicy Test8": true,
        "4.10.9 Valid Policy Mapping Test9": true,
        "4.10.10 Invalid Policy Mapping Test10": true,
        "4.10.11 Valid Policy Mapping Test11": true,
        "4.10.12 Valid Policy Mapping Test12 (Subpart 1)": true,
        "4.10.12 Valid Policy Mapping Test12 (Subpart 2)": true,
        "4.10.13 Valid Policy Mapping Test13 (Subpart 1)": true,
        "4.10.13 Valid Policy Mapping Test13 (Subpart 2)": true,
        "4.10.13 Valid Policy Mapping Test13 (Subpart 3)": true,
        "4.10.14 Valid Policy Mapping Test14": true,
        "4.11.1 Invalid inhibitPolicyMapping Test1": true,
        "4.11.2 Valid inhibitPolicyMapping Test2": true,
        "4.11.3 Invalid inhibitPolicyMapping Test3": true,
        "4.11.4 Valid inhibitPolicyMapping Test4": true,
        "4.11.5 Invalid inhibitPolicyMapping Test5": true,
        "4.11.6 Invalid inhibitPolicyMapping Test6": true,
        "4.11.7 Valid Self-Issued inhibitPolicyMapping Test7": true,
        "4.11.8 Invalid Self-Issued inhibitPolicyMapping Test8": true,
        "4.11.9 Invalid Self-Issued inhibitPolicyMapping Test9": true,
        "4.11.10 Invalid Self-Issued inhibitPolicyMapping Test10": true,
        "4.11.11 Invalid Self-Issued inhibitPolicyMapping Test11": true,
        "4.12.1 Invalid inhibitAnyPolicy Test1": true,
        "4.12.2 Valid inhibitAnyPolicy Test2": true,
        "4.12.3 inhibitAnyPolicy Test3 (Subpart 1)": true,
        "4.12.3 inhibitAnyPolicy Test3 (Subpart 2)": true,
        "4.12.4 Invalid inhibitAnyPolicy Test4": true,
        "4.12.5 Invalid inhibitAnyPolicy Test5": true,
        "4.12.6 Invalid inhibitAnyPolicy Test6": true,
        "4.12.7 Valid Self-Issued inhibitAnyPolicy Test7": true,
        "4.12.8 Invalid Self-Issued inhibitAnyPolicy Test8": true,
        "4.12.9 Valid Self-Issued inhibitAnyPolicy Test9": true,
        "4.12.10 Invalid Self-Issued inhibitAnyPolicy Test10": true,
    }
    for tc in testcases {
        if not policy_tests[tc.name] {
            continue
        }
        t.run(tc.name, function(mutable t: &testing::T) {
            let mutable chain: [&Certificate] = nil
            for c in tc.cert_path {
                let (cert_der, mutable err) = os::read_file(filepath::join(cert_dir, c))
                if err != nil {
                    t.fatal(err)
                }
                let (cert, _re_0_1) = parse_certificate(cert_der)
                err = _re_0_1
                if err != nil {
                    t.fatal(err)
                }
                chain = chain.appending(cert)
            }
            slices::reverse(chain)
            let mutable initial_policies: [OID] = nil
            for pstr in tc.initial_policy_set {
                let (policy, ok) = nist_test_policies[pstr]
                if not ok {
                    t.fatalf("unknown test policy: %s", pstr)
                }
                initial_policies = initial_policies.appending(policy)
            }
            let valid = policies_valid(chain, VerifyOptions {
                certificate_policies: initial_policies,
                inhibit_policy_mapping: tc.initial_policy_mapping_inhibit,
                require_explicit_policy: tc.initial_explicit_policy,
                inhibit_any_policy: tc.initial_any_policy_inhibit,
            })
            if not valid {
                if not tc.should_validate {
                    return
                }
                t.fatalf("Failed to validate: %s", err)
            }
            if not tc.should_validate {
                t.fatal("Expected path validation to fail")
            }
        })
    }
}
