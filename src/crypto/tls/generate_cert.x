// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// Generate a self-signed X.509 certificate for a TLS server. Outputs to
// 'cert.pem' and 'key.pem' and will overwrite existing files.

// Translated from go1.27.5 src/crypto/tls/generate_cert.go
module main

import crypto.ecdsa
import crypto.ed25519
import crypto.elliptic
import crypto.mldsa
import crypto.rand
import crypto.rsa
import crypto.x509
import crypto.x509.pkix
import encoding.pem
import flag
import log
import math.big
import net
import os
import strings
import time

let host = flag::string_val("host", "", "Comma-separated hostnames and IPs to generate a certificate for")

let valid_from = flag::string_val("start-date", "", "Creation date formatted as Jan 1 15:04:05 2011")

let valid_for = flag::duration("duration", 365 * 24 * time::HOUR, "Duration that certificate is valid for")

let is_ca = flag::bool_val("ca", false, "whether this cert should be its own Certificate Authority")

let rsa_bits = flag::int_val("rsa-bits", 2048, "Size of RSA key to generate. Ignored if --ecdsa-curve is set")

let ecdsa_curve = flag::string_val("ecdsa-curve", "", "ECDSA curve to use to generate a key. Valid values are P224, P256 (recommended), P384, P521")

let ed25519_key = flag::bool_val("ed25519", false, "Generate an Ed25519 key")

let mldsa_key = flag::bool_val("mldsa", false, "Generate an ML-DSA-44 key")

function public_key(priv: any) -> any {
    when priv is {
        &rsa::PrivateKey as k => {
            return &k.public_key
        }
        &ecdsa::PrivateKey as k => {
            return &k.public_key
        }
        ed25519::PrivateKey as k => {
            return assert_as<ed25519::PublicKey>(k.public())
        }
        &mldsa::PrivateKey as k => {
            return k.public_key()
        }
        _ => {
            return nil
        }
    }
}

function main() {
    flag::parse()
    if (*host).length() == 0 {
        log::fatalf("Missing required --host parameter")
    }
    let mutable priv: any = nil
    let mutable err: Error = nil
    when *ecdsa_curve is {
        "" => {
            if *ed25519_key {
                (_, priv, err) = ed25519::generate_key(rand::reader)
            } else if *mldsa_key {
                (priv, err) = mldsa::generate_key(mldsa::mldsa44())
            } else {
                (priv, err) = rsa::generate_key(rand::reader, *rsa_bits)
            }
        }
        "P224" => {
            (priv, err) = ecdsa::generate_key(elliptic::p224(), rand::reader)
        }
        "P256" => {
            (priv, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
        }
        "P384" => {
            (priv, err) = ecdsa::generate_key(elliptic::p384(), rand::reader)
        }
        "P521" => {
            (priv, err) = ecdsa::generate_key(elliptic::p521(), rand::reader)
        }
        _ => {
            log::fatalf("Unrecognized elliptic curve: %q", *ecdsa_curve)
        }
    }
    if err != nil {
        log::fatalf("Failed to generate private key: %v", err)
    }
    let mutable key_usage = x509::KEY_USAGE_DIGITAL_SIGNATURE
    {
        let (_, is_rsa) = try_as<&rsa::PrivateKey>(priv)
        if is_rsa {
            key_usage |= x509::KEY_USAGE_KEY_ENCIPHERMENT
        }
    }
    let mutable not_before = time::Time {}
    if (*valid_from).length() == 0 {
        not_before = time::now()
    } else {
        (not_before, err) = time::parse("Jan 2 15:04:05 2006", *valid_from)
        if err != nil {
            log::fatalf("Failed to parse creation date: %v", err)
        }
    }
    let not_after = not_before.add(*valid_for)
    let serial_number_limit = (&big::Int {}).lsh(big::new_int(1), 128)
    let mutable serial_number: &big::Int = nil
    (serial_number, err) = rand::int_val(rand::reader, serial_number_limit)
    if err != nil {
        log::fatalf("Failed to generate serial number: %v", err)
    }
    let mutable template = x509::Certificate {
        serial_number: serial_number,
        subject: pkix::Name { organization: ["Acme Co"] },
        not_before: not_before,
        not_after: not_after,
        key_usage: key_usage,
        ext_key_usage: [x509::EXT_KEY_USAGE_SERVER_AUTH],
        basic_constraints_valid: true,
    }
    let hosts = strings::split(*host, ",")
    for h in hosts {
        {
            let ip = net::parse_ip(h)
            if ip != nil {
                template.ip_addresses = template.ip_addresses.appending(ip)
            } else {
                template.dns_names = template.dns_names.appending(h)
            }
        }
    }
    if *is_ca {
        template.is_ca = true
        template.key_usage |= x509::KEY_USAGE_CERT_SIGN
    }
    let mutable der_bytes: [byte] = nil
    (der_bytes, err) = x509::create_certificate(rand::reader, &template, &template, public_key(priv), priv)
    if err != nil {
        log::fatalf("Failed to create certificate: %v", err)
    }
    let mutable cert_out: &os::File = nil
    (cert_out, err) = os::create("cert.pem")
    if err != nil {
        log::fatalf("Failed to open cert.pem for writing: %v", err)
    }
    {
        let err = pem::encode(cert_out, &pem::Block { type: "CERTIFICATE", bytes: der_bytes })
        if err != nil {
            log::fatalf("Failed to write data to cert.pem: %v", err)
        }
    }
    {
        let err = cert_out.close()
        if err != nil {
            log::fatalf("Error closing cert.pem: %v", err)
        }
    }
    log::print("wrote cert.pem\n")
    let mutable key_out: &os::File = nil
    (key_out, err) = os::open_file("key.pem", os::O_WRONLY | os::O_CREATE | os::O_TRUNC, 0o600)
    if err != nil {
        log::fatalf("Failed to open key.pem for writing: %v", err)
    }
    let mutable priv_bytes: [byte] = nil
    (priv_bytes, err) = x509::marshal_pkcs8_private_key(priv)
    if err != nil {
        log::fatalf("Unable to marshal private key: %v", err)
    }
    {
        let err = pem::encode(key_out, &pem::Block { type: "PRIVATE KEY", bytes: priv_bytes })
        if err != nil {
            log::fatalf("Failed to write data to key.pem: %v", err)
        }
    }
    {
        let err = key_out.close()
        if err != nil {
            log::fatalf("Error closing key.pem: %v", err)
        }
    }
    log::print("wrote key.pem\n")
}
