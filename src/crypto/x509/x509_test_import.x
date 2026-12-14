// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// This file is run by the x509 tests to ensure that a program with minimal
// imports can sign certificates without errors resulting from missing hash
// functions.

// Translated from go1.27.5 src/crypto/x509/x509_test_import.go
module main

import crypto.rand
import crypto.x509
import crypto.x509.pkix
import encoding.pem
import math.big
import strings
import time

function main() {
    let (block, _) = pem::decode(pem_private_key as [byte])
    let (mutable rsa_priv, mutable err) = x509::parse_pkcs1_private_key(block.bytes)
    if err != nil {
        panic("Failed to parse private key: " + err.error())
    }
    let mutable template = x509::Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "test", organization: ["Σ Acme Co"] },
        not_before: time::unix(1000, 0),
        not_after: time::unix(100000, 0),
        key_usage: x509::key_usage_cert_sign,
    }
    {
        (_, err) = x509::create_certificate(rand::reader, &template, &template, &rsa_priv.public_key, rsa_priv)
        if err != nil {
            panic("failed to create certificate with basic imports: " + err.error())
        }
    }
}

let pem_private_key = testing_key("-----BEGIN RSA TESTING KEY-----\nMIICXQIBAAKBgQCw0YNSqI9T1VFvRsIOejZ9feiKz1SgGfbe9Xq5tEzt2yJCsbyg\n+xtcuCswNhdqY5A1ZN7G60HbL4/Hh/TlLhFJ4zNHVylz9mDDx3yp4IIcK2lb566d\nfTD0B5EQ9Iqub4twLUdLKQCBfyhmJJvsEqKxm4J4QWgI+Brh/Pm3d4piPwIDAQAB\nAoGASC6fj6TkLfMNdYHLQqG9kOlPfys4fstarpZD7X+fUBJ/H/7y5DzeZLGCYAIU\n+QeAHWv6TfZIQjReW7Qy00RFJdgwFlTFRCsKXhG5x+IB+jL0Grr08KbgPPDgy4Jm\nxirRHZVtU8lGbkiZX+omDIU28EHLNWL6rFEcTWao/tERspECQQDp2G5Nw0qYWn7H\nWm9Up1zkUTnkUkCzhqtxHbeRvNmHGKE7ryGMJEk2RmgHVstQpsvuFY4lIUSZEjAc\nDUFJERhFAkEAwZH6O1ULORp8sHKDdidyleYcZU8L7y9Y3OXJYqELfddfBgFUZeVQ\nduRmJj7ryu0g0uurOTE+i8VnMg/ostxiswJBAOc64Dd8uLJWKa6uug+XPr91oi0n\nOFtM+xHrNK2jc+WmcSg3UJDnAI3uqMc5B+pERLq0Dc6hStehqHjUko3RnZECQEGZ\neRYWciE+Cre5dzfZkomeXE0xBrhecV0bOq6EKWLSVE+yr6mAl05ThRK9DCfPSOpy\nF6rgN3QiyCA9J/1FluUCQQC5nX+PTU1FXx+6Ri2ZCi6EjEKMHr7gHcABhMinZYOt\nN59pra9UdVQw9jxCU9G7eMyb0jJkNACAuEwakX3gi27b\n-----END RSA TESTING KEY-----\n")

function testing_key(s: string) -> string {
    return strings::replace_all(s, "TESTING KEY", "PRIVATE KEY")
}
