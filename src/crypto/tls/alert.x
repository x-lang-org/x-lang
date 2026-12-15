// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/tls/alert.x
module tls

import strconv

// An AlertError is a TLS alert.
// When using a QUIC transport, QUICConn methods will return an error
// which wraps AlertError rather than sending a TLS alert.
export type AlertError = uint8

export function (e: AlertError).error() -> string {
    return (e as Alert).string()
}

type Alert = uint8

// alert level
const ALERT_LEVEL_WARNING = 1

const ALERT_LEVEL_ERROR = 2

const ALERT_CLOSE_NOTIFY: Alert = 0

const ALERT_UNEXPECTED_MESSAGE: Alert = 10

const ALERT_BAD_RECORD_MAC: Alert = 20

const ALERT_DECRYPTION_FAILED: Alert = 21

const ALERT_RECORD_OVERFLOW: Alert = 22

const ALERT_DECOMPRESSION_FAILURE: Alert = 30

const ALERT_HANDSHAKE_FAILURE: Alert = 40

const ALERT_BAD_CERTIFICATE: Alert = 42

const ALERT_UNSUPPORTED_CERTIFICATE: Alert = 43

const ALERT_CERTIFICATE_REVOKED: Alert = 44

const ALERT_CERTIFICATE_EXPIRED: Alert = 45

const ALERT_CERTIFICATE_UNKNOWN: Alert = 46

const ALERT_ILLEGAL_PARAMETER: Alert = 47

const ALERT_UNKNOWN_CA: Alert = 48

const ALERT_ACCESS_DENIED: Alert = 49

const ALERT_DECODE_ERROR: Alert = 50

const ALERT_DECRYPT_ERROR: Alert = 51

const ALERT_EXPORT_RESTRICTION: Alert = 60

const ALERT_PROTOCOL_VERSION: Alert = 70

const ALERT_INSUFFICIENT_SECURITY: Alert = 71

const ALERT_INTERNAL_ERROR: Alert = 80

const ALERT_INAPPROPRIATE_FALLBACK: Alert = 86

const ALERT_USER_CANCELED: Alert = 90

const ALERT_NO_RENEGOTIATION: Alert = 100

const ALERT_MISSING_EXTENSION: Alert = 109

const ALERT_UNSUPPORTED_EXTENSION: Alert = 110

const ALERT_CERTIFICATE_UNOBTAINABLE: Alert = 111

const ALERT_UNRECOGNIZED_NAME: Alert = 112

const ALERT_BAD_CERTIFICATE_STATUS_RESPONSE: Alert = 113

const ALERT_BAD_CERTIFICATE_HASH_VALUE: Alert = 114

const ALERT_UNKNOWN_PSK_IDENTITY: Alert = 115

const ALERT_CERTIFICATE_REQUIRED: Alert = 116

const ALERT_NO_APPLICATION_PROTOCOL: Alert = 120

const ALERT_ECH_REQUIRED: Alert = 121

let alert_text: {Alert: string} = {
    ALERT_CLOSE_NOTIFY: "close notify",
    ALERT_UNEXPECTED_MESSAGE: "unexpected message",
    ALERT_BAD_RECORD_MAC: "bad record MAC",
    ALERT_DECRYPTION_FAILED: "decryption failed",
    ALERT_RECORD_OVERFLOW: "record overflow",
    ALERT_DECOMPRESSION_FAILURE: "decompression failure",
    ALERT_HANDSHAKE_FAILURE: "handshake failure",
    ALERT_BAD_CERTIFICATE: "bad certificate",
    ALERT_UNSUPPORTED_CERTIFICATE: "unsupported certificate",
    ALERT_CERTIFICATE_REVOKED: "revoked certificate",
    ALERT_CERTIFICATE_EXPIRED: "expired certificate",
    ALERT_CERTIFICATE_UNKNOWN: "unknown certificate",
    ALERT_ILLEGAL_PARAMETER: "illegal parameter",
    ALERT_UNKNOWN_CA: "unknown certificate authority",
    ALERT_ACCESS_DENIED: "access denied",
    ALERT_DECODE_ERROR: "error decoding message",
    ALERT_DECRYPT_ERROR: "error decrypting message",
    ALERT_EXPORT_RESTRICTION: "export restriction",
    ALERT_PROTOCOL_VERSION: "protocol version not supported",
    ALERT_INSUFFICIENT_SECURITY: "insufficient security level",
    ALERT_INTERNAL_ERROR: "internal error",
    ALERT_INAPPROPRIATE_FALLBACK: "inappropriate fallback",
    ALERT_USER_CANCELED: "user canceled",
    ALERT_NO_RENEGOTIATION: "no renegotiation",
    ALERT_MISSING_EXTENSION: "missing extension",
    ALERT_UNSUPPORTED_EXTENSION: "unsupported extension",
    ALERT_CERTIFICATE_UNOBTAINABLE: "certificate unobtainable",
    ALERT_UNRECOGNIZED_NAME: "unrecognized name",
    ALERT_BAD_CERTIFICATE_STATUS_RESPONSE: "bad certificate status response",
    ALERT_BAD_CERTIFICATE_HASH_VALUE: "bad certificate hash value",
    ALERT_UNKNOWN_PSK_IDENTITY: "unknown PSK identity",
    ALERT_CERTIFICATE_REQUIRED: "certificate required",
    ALERT_NO_APPLICATION_PROTOCOL: "no application protocol",
    ALERT_ECH_REQUIRED: "encrypted client hello required",
}

export function (e: Alert).string() -> string {
    let (s, ok) = alert_text[e]
    if ok {
        return "tls: " + s
    }
    return "tls: alert(" + strconv::itoa(e as integer) + ")"
}

export function (e: Alert).error() -> string {
    return e.string()
}
