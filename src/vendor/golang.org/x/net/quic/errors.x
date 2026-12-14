// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/errors.go
module quic

import fmt

// A transportError is a transport error code from RFC 9000 Section 20.1.
// The transportError type doesn't implement the error interface to ensure we always
// distinguish between errors sent to and received from the peer.
// See the localTransportError and peerTransportError types below.
type TransportError = uint64

const ERR_NO = 0x00 as TransportError

const ERR_INTERNAL = 0x01 as TransportError

const ERR_CONNECTION_REFUSED = 0x02 as TransportError

const ERR_FLOW_CONTROL = 0x03 as TransportError

const ERR_STREAM_LIMIT = 0x04 as TransportError

const ERR_STREAM_STATE = 0x05 as TransportError

const ERR_FINAL_SIZE = 0x06 as TransportError

const ERR_FRAME_ENCODING = 0x07 as TransportError

const ERR_TRANSPORT_PARAMETER = 0x08 as TransportError

const ERR_CONNECTION_ID_LIMIT = 0x09 as TransportError

const ERR_PROTOCOL_VIOLATION = 0x0a as TransportError

const ERR_INVALID_TOKEN = 0x0b as TransportError

const ERR_APPLICATION_ERROR = 0x0c as TransportError

const ERR_CRYPTO_BUFFER_EXCEEDED = 0x0d as TransportError

const ERR_KEY_UPDATE_ERROR = 0x0e as TransportError

const ERR_AEAD_LIMIT_REACHED = 0x0f as TransportError

const ERR_NO_VIABLE_PATH = 0x10 as TransportError

const ERR_TLS_BASE = 0x0100 as TransportError

export function (e: TransportError).string() -> string {
    when e is {
        ERR_NO => {
            return "NO_ERROR"
        }
        ERR_INTERNAL => {
            return "INTERNAL_ERROR"
        }
        ERR_CONNECTION_REFUSED => {
            return "CONNECTION_REFUSED"
        }
        ERR_FLOW_CONTROL => {
            return "FLOW_CONTROL_ERROR"
        }
        ERR_STREAM_LIMIT => {
            return "STREAM_LIMIT_ERROR"
        }
        ERR_STREAM_STATE => {
            return "STREAM_STATE_ERROR"
        }
        ERR_FINAL_SIZE => {
            return "FINAL_SIZE_ERROR"
        }
        ERR_FRAME_ENCODING => {
            return "FRAME_ENCODING_ERROR"
        }
        ERR_TRANSPORT_PARAMETER => {
            return "TRANSPORT_PARAMETER_ERROR"
        }
        ERR_CONNECTION_ID_LIMIT => {
            return "CONNECTION_ID_LIMIT_ERROR"
        }
        ERR_PROTOCOL_VIOLATION => {
            return "PROTOCOL_VIOLATION"
        }
        ERR_INVALID_TOKEN => {
            return "INVALID_TOKEN"
        }
        ERR_APPLICATION_ERROR => {
            return "APPLICATION_ERROR"
        }
        ERR_CRYPTO_BUFFER_EXCEEDED => {
            return "CRYPTO_BUFFER_EXCEEDED"
        }
        ERR_KEY_UPDATE_ERROR => {
            return "KEY_UPDATE_ERROR"
        }
        ERR_AEAD_LIMIT_REACHED => {
            return "AEAD_LIMIT_REACHED"
        }
        ERR_NO_VIABLE_PATH => {
            return "NO_VIABLE_PATH"
        }
    }
    if e >= 0x0100 and e <= 0x01ff {
        return fmt::sprintf("CRYPTO_ERROR(%v)", (e as uint64) & 0xff)
    }
    return fmt::sprintf("ERROR %d", e as uint64)
}

// A localTransportError is an error sent to the peer.
struct LocalTransportError {
    code: TransportError,
    reason: string,
}

export function (e: LocalTransportError).error() -> string {
    if e.reason == "" {
        return fmt::sprintf("closed connection: %v", e.code)
    }
    return fmt::sprintf("closed connection: %v: %q", e.code, e.reason)
}

// A peerTransportError is an error received from the peer.
struct PeerTransportError {
    code: TransportError,
    reason: string,
}

export function (e: PeerTransportError).error() -> string {
    return fmt::sprintf("peer closed connection: %v: %q", e.code, e.reason)
}

// A StreamErrorCode is an application protocol error code (RFC 9000, Section 20.2)
// indicating why a stream is being closed.
export type StreamErrorCode = uint64

export function (e: StreamErrorCode).error() -> string {
    return fmt::sprintf("stream error code %v", e as uint64)
}

// An ApplicationError is an application protocol error code (RFC 9000, Section 20.2).
// Application protocol errors may be sent when terminating a stream or connection.
export struct ApplicationError {
    export code: uint64,
    export reason: string,
}

export function (e: &ApplicationError).error() -> string {
    return fmt::sprintf("peer closed connection: %v: %q", e.code, e.reason)
}

// ApplicationError.is reports a match if err is an *ApplicationError with a matching Code.
export function (e: &ApplicationError).is(err: Error) -> boolean {
    let (e2, ok) = try_as<&ApplicationError>(err)
    return ok and e2.code == e.code
}
