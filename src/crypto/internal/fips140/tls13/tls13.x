// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package tls13 implements the TLS 1.3 Key Schedule as specified in RFC 8446,
// Section 7.1 and allowed by FIPS 140-3 IG 2.4.B Resolution 7.

// Translated from go1.27.5 src/crypto/internal/fips140/tls13/tls13.go
module tls13

import crypto.internal.fips140.hkdf
import crypto.internal.fips140deps.byteorder
import hash

// expand_label implements HKDF-Expand-Label from RFC 8446, Section 7.1.
export function expand_label<H: hash::Hash>(hash: () -> H, secret: [byte], label: string, context: [byte], length: integer) -> [byte] {
    if "tls13 ".length() + label.length() > 255 or context.length() > 255 {
        panic("tls13: label or context too long")
    }
    let mutable hkdf_label = ([byte])::with_capacity(2 + 1 + "tls13 ".length() + label.length() + 1 + context.length())
    hkdf_label = byteorder::be_append_uint16(hkdf_label, length as uint16)
    hkdf_label = hkdf_label.appending(("tls13 ".length() + label.length()) as byte)
    hkdf_label = hkdf_label.extend("tls13 ")
    hkdf_label = hkdf_label.extend(label)
    hkdf_label = hkdf_label.appending(context.length() as byte)
    hkdf_label = hkdf_label.extend(context)
    return hkdf::expand(hash, secret, hkdf_label as string, length)
}

function extract<H: hash::Hash>(hash: () -> H, mutable new_secret: [byte], current_secret: [byte]) -> [byte] {
    if new_secret == nil {
        new_secret = ([byte])::with_length(hash().size())
    }
    return hkdf::extract(hash, new_secret, current_secret)
}

function derive_secret<H: hash::Hash>(hash: () -> H, secret: [byte], label: string, mutable transcript: hash::Hash) -> [byte] {
    if transcript == nil {
        transcript = hash()
    }
    return expand_label(hash, secret, label, transcript.sum(nil), transcript.size())
}

const RESUMPTION_BINDER_LABEL = "res binder"

const CLIENT_EARLY_TRAFFIC_LABEL = "c e traffic"

const CLIENT_HANDSHAKE_TRAFFIC_LABEL = "c hs traffic"

const SERVER_HANDSHAKE_TRAFFIC_LABEL = "s hs traffic"

const CLIENT_APPLICATION_TRAFFIC_LABEL = "c ap traffic"

const SERVER_APPLICATION_TRAFFIC_LABEL = "s ap traffic"

const EARLY_EXPORTER_LABEL = "e exp master"

const EXPORTER_LABEL = "exp master"

const RESUMPTION_LABEL = "res master"

export struct EarlySecret {
    secret: [byte],
    hash: () -> hash::Hash,
}

export function new_early_secret<H: hash::Hash>(h: () -> H, psk: [byte]) -> &EarlySecret {
    return &EarlySecret { secret: extract(h, psk, nil), hash: function() -> hash::Hash {
        return h()
    } }
}

export function (s: &EarlySecret).resumption_binder_key() -> [byte] {
    return derive_secret(s.hash, s.secret, RESUMPTION_BINDER_LABEL, nil)
}

// EarlySecret.client_early_traffic_secret derives the client_early_traffic_secret from the
// early secret and the transcript up to the ClientHello.
export function (s: &EarlySecret).client_early_traffic_secret(transcript: hash::Hash) -> [byte] {
    return derive_secret(s.hash, s.secret, CLIENT_EARLY_TRAFFIC_LABEL, transcript)
}

export struct HandshakeSecret {
    secret: [byte],
    hash: () -> hash::Hash,
}

export function (s: &EarlySecret).handshake_secret(shared_secret: [byte]) -> &HandshakeSecret {
    let derived = derive_secret(s.hash, s.secret, "derived", nil)
    return &HandshakeSecret { secret: extract(s.hash, shared_secret, derived), hash: s.hash }
}

// HandshakeSecret.client_handshake_traffic_secret derives the client_handshake_traffic_secret from
// the handshake secret and the transcript up to the ServerHello.
export function (s: &HandshakeSecret).client_handshake_traffic_secret(transcript: hash::Hash) -> [byte] {
    return derive_secret(s.hash, s.secret, CLIENT_HANDSHAKE_TRAFFIC_LABEL, transcript)
}

// HandshakeSecret.server_handshake_traffic_secret derives the server_handshake_traffic_secret from
// the handshake secret and the transcript up to the ServerHello.
export function (s: &HandshakeSecret).server_handshake_traffic_secret(transcript: hash::Hash) -> [byte] {
    return derive_secret(s.hash, s.secret, SERVER_HANDSHAKE_TRAFFIC_LABEL, transcript)
}

export struct MasterSecret {
    secret: [byte],
    hash: () -> hash::Hash,
}

export function (s: &HandshakeSecret).master_secret() -> &MasterSecret {
    let derived = derive_secret(s.hash, s.secret, "derived", nil)
    return &MasterSecret { secret: extract(s.hash, nil, derived), hash: s.hash }
}

// MasterSecret.client_application_traffic_secret derives the client_application_traffic_secret_0
// from the master secret and the transcript up to the server Finished.
export function (s: &MasterSecret).client_application_traffic_secret(transcript: hash::Hash) -> [byte] {
    return derive_secret(s.hash, s.secret, CLIENT_APPLICATION_TRAFFIC_LABEL, transcript)
}

// MasterSecret.server_application_traffic_secret derives the server_application_traffic_secret_0
// from the master secret and the transcript up to the server Finished.
export function (s: &MasterSecret).server_application_traffic_secret(transcript: hash::Hash) -> [byte] {
    return derive_secret(s.hash, s.secret, SERVER_APPLICATION_TRAFFIC_LABEL, transcript)
}

// MasterSecret.resumption_master_secret derives the resumption_master_secret from the master secret
// and the transcript up to the client Finished.
export function (s: &MasterSecret).resumption_master_secret(transcript: hash::Hash) -> [byte] {
    return derive_secret(s.hash, s.secret, RESUMPTION_LABEL, transcript)
}

export struct ExporterMasterSecret {
    secret: [byte],
    hash: () -> hash::Hash,
}

// MasterSecret.exporter_master_secret derives the exporter_master_secret from the master secret
// and the transcript up to the server Finished.
export function (s: &MasterSecret).exporter_master_secret(transcript: hash::Hash) -> &ExporterMasterSecret {
    return &ExporterMasterSecret { secret: derive_secret(s.hash, s.secret, EXPORTER_LABEL, transcript), hash: s.hash }
}

// EarlySecret.early_exporter_master_secret derives the exporter_master_secret from the early secret
// and the transcript up to the ClientHello.
export function (s: &EarlySecret).early_exporter_master_secret(transcript: hash::Hash) -> &ExporterMasterSecret {
    return &ExporterMasterSecret { secret: derive_secret(s.hash, s.secret, EARLY_EXPORTER_LABEL, transcript), hash: s.hash }
}

export function (s: &ExporterMasterSecret).exporter(label: string, context: [byte], length: integer) -> [byte] {
    let secret = derive_secret(s.hash, s.secret, label, nil)
    let h = s.hash()
    h.write(context)
    return expand_label(s.hash, secret, "exporter", h.sum(nil), length)
}

export function testing_only_exporter_secret(s: &ExporterMasterSecret) -> [byte] {
    return s.secret
}
