// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !nethttpomithttp2

// Translated from go1.27.5 src/net/http/h2_error_test.go
module http

import errors
import fmt
import net.http.internal.http2
import testing

type ExternalStreamErrorCode = uint32

struct ExternalStreamError {
    export stream_id: uint32,
    export code: ExternalStreamErrorCode,
    export cause: Error,
}

export function (e: ExternalStreamError).error() -> string {
    return fmt::sprintf("ID %v, code %v", e.stream_id, e.code)
}

export function test_stream_error(mutable t: &testing::T) {
    let stream_err = http2::StreamError { stream_id: 42, code: http2::ERR_CODE_PROTOCOL }
    let (ext_stream_err, ok) = errors::as_type<ExternalStreamError>(stream_err)
    if not ok {
        t.common.fatalf("errors.AsType failed")
    }
    if ext_stream_err.stream_id != stream_err.stream_id {
        t.common.errorf("got StreamID %v, expected %v", ext_stream_err.stream_id, stream_err.stream_id)
    }
    if ext_stream_err.cause != stream_err.cause {
        t.common.errorf("got Cause %v, expected %v", ext_stream_err.cause, stream_err.cause)
    }
    if ext_stream_err.code as uint32 != stream_err.code as uint32 {
        t.common.errorf("got Code %v, expected %v", ext_stream_err.code, stream_err.code)
    }
}
