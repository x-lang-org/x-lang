// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/http3/errors.go
module http3

import fmt

// Http3Error is an HTTP/3 error code.
type Http3Error = integer

// https://www.rfc-editor.org/rfc/rfc9114.html#section-8.1
const ERR_H3_NO_ERROR = 0x0100 as Http3Error

const ERR_H3_GENERAL_PROTOCOL_ERROR = 0x0101 as Http3Error

const ERR_H3_INTERNAL_ERROR = 0x0102 as Http3Error

const ERR_H3_STREAM_CREATION_ERROR = 0x0103 as Http3Error

const ERR_H3_CLOSED_CRITICAL_STREAM = 0x0104 as Http3Error

const ERR_H3_FRAME_UNEXPECTED = 0x0105 as Http3Error

const ERR_H3_FRAME_ERROR = 0x0106 as Http3Error

const ERR_H3_EXCESSIVE_LOAD = 0x0107 as Http3Error

const ERR_H3_ID_ERROR = 0x0108 as Http3Error

const ERR_H3_SETTINGS_ERROR = 0x0109 as Http3Error

const ERR_H3_MISSING_SETTINGS = 0x010a as Http3Error

const ERR_H3_REQUEST_REJECTED = 0x010b as Http3Error

const ERR_H3_REQUEST_CANCELLED = 0x010c as Http3Error

const ERR_H3_REQUEST_INCOMPLETE = 0x010d as Http3Error

const ERR_H3_MESSAGE_ERROR = 0x010e as Http3Error

const ERR_H3_CONNECT_ERROR = 0x010f as Http3Error

const ERR_H3_VERSION_FALLBACK = 0x0110 as Http3Error

// https://www.rfc-editor.org/rfc/rfc9204.html#section-8.3
const ERR_QPACK_DECOMPRESSION_FAILED = 0x0200 as Http3Error

const ERR_QPACK_ENCODER_STREAM_ERROR = 0x0201 as Http3Error

const ERR_QPACK_DECODER_STREAM_ERROR = 0x0202 as Http3Error

export function (e: Http3Error).error() -> string {
    when e is {
        ERR_H3_NO_ERROR => {
            return "H3_NO_ERROR"
        }
        ERR_H3_GENERAL_PROTOCOL_ERROR => {
            return "H3_GENERAL_PROTOCOL_ERROR"
        }
        ERR_H3_INTERNAL_ERROR => {
            return "H3_INTERNAL_ERROR"
        }
        ERR_H3_STREAM_CREATION_ERROR => {
            return "H3_STREAM_CREATION_ERROR"
        }
        ERR_H3_CLOSED_CRITICAL_STREAM => {
            return "H3_CLOSED_CRITICAL_STREAM"
        }
        ERR_H3_FRAME_UNEXPECTED => {
            return "H3_FRAME_UNEXPECTED"
        }
        ERR_H3_FRAME_ERROR => {
            return "H3_FRAME_ERROR"
        }
        ERR_H3_EXCESSIVE_LOAD => {
            return "H3_EXCESSIVE_LOAD"
        }
        ERR_H3_ID_ERROR => {
            return "H3_ID_ERROR"
        }
        ERR_H3_SETTINGS_ERROR => {
            return "H3_SETTINGS_ERROR"
        }
        ERR_H3_MISSING_SETTINGS => {
            return "H3_MISSING_SETTINGS"
        }
        ERR_H3_REQUEST_REJECTED => {
            return "H3_REQUEST_REJECTED"
        }
        ERR_H3_REQUEST_CANCELLED => {
            return "H3_REQUEST_CANCELLED"
        }
        ERR_H3_REQUEST_INCOMPLETE => {
            return "H3_REQUEST_INCOMPLETE"
        }
        ERR_H3_MESSAGE_ERROR => {
            return "H3_MESSAGE_ERROR"
        }
        ERR_H3_CONNECT_ERROR => {
            return "H3_CONNECT_ERROR"
        }
        ERR_H3_VERSION_FALLBACK => {
            return "H3_VERSION_FALLBACK"
        }
        ERR_QPACK_DECOMPRESSION_FAILED => {
            return "QPACK_DECOMPRESSION_FAILED"
        }
        ERR_QPACK_ENCODER_STREAM_ERROR => {
            return "QPACK_ENCODER_STREAM_ERROR"
        }
        ERR_QPACK_DECODER_STREAM_ERROR => {
            return "QPACK_DECODER_STREAM_ERROR"
        }
    }
    return fmt::sprintf("H3_ERROR_%v", e as integer)
}

// A streamError is an error which terminates a stream, but not the connection.
// https://www.rfc-editor.org/rfc/rfc9114.html#section-8-1
struct StreamError {
    code: Http3Error,
    message: string,
}

export function (e: &StreamError).error() -> string {
    return e.message
}

export function (e: &StreamError).unwrap() -> Error {
    return e.code
}

// A connectionError is an error which results in the entire connection closing.
// https://www.rfc-editor.org/rfc/rfc9114.html#section-8-2
struct ConnectionError {
    code: Http3Error,
    message: string,
}

export function (e: &ConnectionError).error() -> string {
    return e.message
}

export function (e: &ConnectionError).unwrap() -> Error {
    return e.code
}
