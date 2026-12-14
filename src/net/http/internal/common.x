// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/common.go
module internal

import errors

export let err_abort_handler = errors::new("net/http: abort Handler")

export let err_body_not_allowed = errors::new("http: request method or response status code does not allow body")

export let err_request_canceled = errors::new("net/http: request canceled")

export let err_skip_alt_protocol = errors::new("net/http: skip alternate protocol")
