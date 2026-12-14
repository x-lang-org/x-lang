// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package tls partially implements TLS 1.2, as specified in RFC 5246,
// and TLS 1.3, as specified in RFC 8446.
//
// # FIPS 140-3 mode
//
// When the program is in [FIPS 140-3 mode], this package behaves as if only
// SP 800-140C and SP 800-140D approved protocol versions, cipher suites,
// signature algorithms, certificate public key types and sizes, and key
// exchange and derivation algorithms were implemented. Others are silently
// ignored and not negotiated, or rejected. This set may depend on the
// algorithms supported by the FIPS 140-3 Go Cryptographic Module selected with
// GOFIPS140, and may change across Go versions.
//
// [FIPS 140-3 mode]: https://go.dev/doc/security/fips140

// Translated from go1.27.5 src/crypto/tls/tls.go
module tls

import context
import crypto
import crypto.ecdsa
import crypto.ed25519
import crypto.mldsa
import crypto.rsa
import crypto.x509
import encoding.pem
import errors
import fmt
import net
import os
import strings

// server returns a new TLS server side connection
// using conn as the underlying transport.
// The configuration config must be non-nil and must include
// at least one certificate or else set GetCertificate.
export function server(conn: net::Conn, config: &Config) -> &Conn {
    let mutable c = &Conn { conn: conn, config: config }
    c.handshake_fn = c.server_handshake
    return c
}

// client returns a new TLS client side connection
// using conn as the underlying transport.
// The config cannot be nil: users must set either ServerName or
// InsecureSkipVerify in the config.
export function client(conn: net::Conn, config: &Config) -> &Conn {
    let mutable c = &Conn { conn: conn, config: config, is_client: true }
    c.handshake_fn = c.client_handshake
    return c
}

// A listener implements a network listener (net.Listener) for TLS connections.
struct Listener {
    export listener: net::Listener,
    config: &Config,
}

export function (self_recv: Listener).addr() -> net::Addr {
    return self_recv.listener.addr()
}

export function (self_recv: Listener).close() -> Error {
    return self_recv.listener.close()
}

// Listener.accept waits for and returns the next incoming TLS connection.
// The returned connection is of type *Conn.
export function (l: &Listener).accept() -> (net::Conn, Error) {
    let (c, err) = l.listener.accept()
    if err != nil {
        return (nil, err)
    }
    return (server(c, l.config), nil)
}

// new_listener creates a Listener which accepts connections from an inner
// Listener and wraps each connection with `server`.
// The configuration config must be non-nil and must include
// at least one certificate or else set GetCertificate.
export function new_listener(inner: net::Listener, config: &Config) -> net::Listener {
    let mutable l = &Listener {}
    l.listener = inner
    l.config = config
    return l
}

// listen creates a TLS listener accepting connections on the
// given network address using net.Listen.
// The configuration config must be non-nil and must include
// at least one certificate or else set GetCertificate.
export function listen(network: string, laddr: string, config: &Config) -> (net::Listener, Error) {
    if config == nil or (config.certificates.length() == 0 and config.get_certificate == nil and config.get_config_for_client == nil) {
        return (nil, errors::new("tls: neither Certificates, GetCertificate, nor GetConfigForClient set in Config"))
    }
    let (l, err) = net::listen(network, laddr)
    if err != nil {
        return (nil, err)
    }
    return (new_listener(l, config), nil)
}

struct TimeoutError {}

export function (TimeoutError).error() -> string {
    return "tls: DialWithDialer timed out"
}

export function (TimeoutError).timeout() -> boolean {
    return true
}

export function (TimeoutError).temporary() -> boolean {
    return true
}

// dial_with_dialer connects to the given network address using dialer.Dial and
// then initiates a TLS handshake, returning the resulting TLS connection. Any
// timeout or deadline given in the dialer apply to connection and TLS
// handshake as a whole.
// DialWithDialer interprets a nil configuration as equivalent to the zero
// configuration; see the documentation of `Config` for the defaults.
// DialWithDialer uses context.Background internally; to specify the context,
// use `Dialer.dial_context` with NetDialer set to the desired dialer.
export function dial_with_dialer(dialer: &net::Dialer, network: string, addr: string, config: &Config) -> (&Conn, Error) {
    return dial_inner(context::background(), dialer, network, addr, config)
}

function dial_inner(mutable ctx: context::Context, mutable net_dialer: &net::Dialer, network: string, addr: string, mutable config: &Config) -> (&Conn, Error) {
    if net_dialer.timeout != 0 {
        let mutable cancel: context::CancelFunc = nil
        (ctx, cancel) = context::with_timeout(ctx, net_dialer.timeout)
        defer cancel()
    }
    if not net_dialer.deadline.is_zero() {
        let mutable cancel: context::CancelFunc = nil
        (ctx, cancel) = context::with_deadline(ctx, net_dialer.deadline)
        defer cancel()
    }
    let (raw_conn, err) = net_dialer.dial_context(ctx, network, addr)
    if err != nil {
        return (nil, err)
    }
    let mutable colon_pos = strings::last_index(addr, ":")
    if colon_pos == -1 {
        colon_pos = addr.length()
    }
    let hostname = addr[..<colon_pos]
    if config == nil {
        config = default_config()
    }
    if config.server_name == "" {
        let mutable c = config.clone()
        c.server_name = hostname
        config = c
    }
    let mutable conn = client(raw_conn, config)
    {
        let err = conn.handshake_context(ctx)
        if err != nil {
            raw_conn.close()
            return (nil, err)
        }
    }
    return (conn, nil)
}

// dial connects to the given network address using net.Dial
// and then initiates a TLS handshake, returning the resulting
// TLS connection.
// Dial interprets a nil configuration as equivalent to
// the zero configuration; see the documentation of Config
// for the defaults.
export function dial(network: string, addr: string, config: &Config) -> (&Conn, Error) {
    return dial_with_dialer(&net::Dialer {}, network, addr, config)
}

// Dialer dials TLS connections given a configuration and a Dialer for the
// underlying connection.
export struct Dialer {
    export net_dialer: &net::Dialer,
    export config: &Config,
}

// Dialer.dial connects to the given network address and initiates a TLS
// handshake, returning the resulting TLS connection.
// The returned `Conn`, if any, will always be of type *`Conn`.
// Dial uses context.Background internally; to specify the context,
// use `Dialer.dial_context`.
export function (mutable d: &Dialer).dial(network: string, addr: string) -> (net::Conn, Error) {
    return d.dial_context(context::background(), network, addr)
}

function (d: &Dialer).net_dialer_inner() -> &net::Dialer {
    if d.net_dialer != nil {
        return d.net_dialer
    }
    return &net::Dialer {}
}

// Dialer.dial_context connects to the given network address and initiates a TLS
// handshake, returning the resulting TLS connection.
// The provided Context must be non-nil. If the context expires before
// the connection is complete, an error is returned. Once successfully
// connected, any expiration of the context will not affect the
// connection.
// The returned `Conn`, if any, will always be of type *`Conn`.
export function (mutable d: &Dialer).dial_context(ctx: context::Context, network: string, addr: string) -> (net::Conn, Error) {
    let (c, err) = dial_inner(ctx, d.net_dialer_inner(), network, addr, d.config)
    if err != nil {
        return (nil, err)
    }
    return (c, nil)
}

// load_x509_key_pair reads and parses a public/private key pair from a pair of
// files. The files must contain PEM encoded data. The certificate file may
// contain intermediate certificates following the leaf certificate to form a
// certificate chain. On successful return, Certificate.Leaf will be populated.
export function load_x509_key_pair(cert_file: string, key_file: string) -> (Certificate, Error) {
    let (cert_pem_block, mutable err) = os::read_file(cert_file)
    if err != nil {
        return (Certificate {}, err)
    }
    let mutable key_pem_block: [byte] = nil
    (key_pem_block, err) = os::read_file(key_file)
    if err != nil {
        return (Certificate {}, err)
    }
    return x509_key_pair(cert_pem_block, key_pem_block)
}

// x509_key_pair parses a public/private key pair from a pair of
// PEM encoded data. On successful return, Certificate.Leaf will be populated.
export function x509_key_pair(mutable cert_pem_block: [byte], mutable key_pem_block: [byte]) -> (Certificate, Error) {
    let fail = function(err: Error) -> (Certificate, Error) {
        return (Certificate {}, err)
    }
    let mutable cert = Certificate {}
    let mutable skipped_block_types: [string] = nil
    loop {
        let mutable cert_der_block: &pem::Block = nil
        (cert_der_block, cert_pem_block) = pem::decode(cert_pem_block)
        if cert_der_block == nil {
            break
        }
        if cert_der_block.type == "CERTIFICATE" {
            cert.certificate = cert.certificate.appending(cert_der_block.bytes)
        } else {
            skipped_block_types = skipped_block_types.appending(cert_der_block.type)
        }
    }
    if cert.certificate.length() == 0 {
        if skipped_block_types.length() == 0 {
            return fail(errors::new("tls: failed to find any PEM data in certificate input"))
        }
        if skipped_block_types.length() == 1 and strings::has_suffix(skipped_block_types[0], "PRIVATE KEY") {
            return fail(errors::new("tls: failed to find certificate PEM data in certificate input, but did find a private key; PEM inputs may have been switched"))
        }
        return fail(fmt::errorf("tls: failed to find \"CERTIFICATE\" PEM block in certificate input after skipping PEM blocks of the following types: %v", skipped_block_types))
    }
    skipped_block_types = skipped_block_types[..<0]
    let mutable key_der_block: &pem::Block = nil
    loop {
        (key_der_block, key_pem_block) = pem::decode(key_pem_block)
        if key_der_block == nil {
            if skipped_block_types.length() == 0 {
                return fail(errors::new("tls: failed to find any PEM data in key input"))
            }
            if skipped_block_types.length() == 1 and skipped_block_types[0] == "CERTIFICATE" {
                return fail(errors::new("tls: found a certificate rather than a key in the PEM for the private key"))
            }
            return fail(fmt::errorf("tls: failed to find PEM block with type ending in \"PRIVATE KEY\" in key input after skipping PEM blocks of the following types: %v", skipped_block_types))
        }
        if key_der_block.type == "PRIVATE KEY" or strings::has_suffix(key_der_block.type, " PRIVATE KEY") {
            break
        }
        skipped_block_types = skipped_block_types.appending(key_der_block.type)
    }
    let (x509_cert, mutable err) = x509::parse_certificate(cert.certificate[0])
    if err != nil {
        return fail(err)
    }
    cert.leaf = x509_cert
    (cert.private_key, err) = parse_private_key(key_der_block.bytes)
    if err != nil {
        return fail(err)
    }
    when x509_cert.public_key is {
        &rsa::PublicKey as pub => {
            let (mutable priv, ok) = try_as<&rsa::PrivateKey>(cert.private_key)
            if not ok {
                return fail(errors::new("tls: private key type does not match public key type"))
            }
            if not priv.public_key.equal(pub) {
                return fail(errors::new("tls: private key does not match public key"))
            }
        }
        &ecdsa::PublicKey as pub => {
            let (mutable priv, ok) = try_as<&ecdsa::PrivateKey>(cert.private_key)
            if not ok {
                return fail(errors::new("tls: private key type does not match public key type"))
            }
            if not priv.public_key.equal(pub) {
                return fail(errors::new("tls: private key does not match public key"))
            }
        }
        ed25519::PublicKey as pub => {
            let (priv, ok) = try_as<ed25519::PrivateKey>(cert.private_key)
            if not ok {
                return fail(errors::new("tls: private key type does not match public key type"))
            }
            if not (assert_as<ed25519::PublicKey>(priv.public())).equal(pub) {
                return fail(errors::new("tls: private key does not match public key"))
            }
        }
        &mldsa::PublicKey as pub => {
            let (mutable priv, ok) = try_as<&mldsa::PrivateKey>(cert.private_key)
            if not ok {
                return fail(errors::new("tls: private key type does not match public key type"))
            }
            if not priv.public_key().equal(pub) {
                return fail(errors::new("tls: private key does not match public key"))
            }
        }
        _ => {
            return fail(errors::new("tls: unknown public key algorithm"))
        }
    }
    return (cert, nil)
}

// Attempt to parse the given private key DER block. OpenSSL 0.9.8 generates
// PKCS #1 private keys by default, while OpenSSL 1.0.0 generates PKCS #8 keys.
// OpenSSL ecparam generates SEC1 EC private keys for ECDSA. We try all three.
function parse_private_key(der: [byte]) -> (crypto::PrivateKey, Error) {
    let (mutable key, mutable err) = x509::parse_pkcs8_private_key(der)
    let pkcs8_err = err
    if err != nil {
        (key, err) = x509::parse_pkcs1_private_key(der)
    }
    if err != nil {
        (key, err) = x509::parse_ec_private_key(der)
    }
    if err != nil {
        return (nil, fmt::errorf("tls: failed to parse private key: %w", pkcs8_err))
    }
    when key is {
        &rsa::PrivateKey | &ecdsa::PrivateKey | ed25519::PrivateKey | &mldsa::PrivateKey as key => {
            return (key, nil)
        }
        _ => {
            return (nil, errors::new("tls: found unknown private key type in PKCS#8 wrapping"))
        }
    }
}
