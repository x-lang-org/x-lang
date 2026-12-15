// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/io/export_test.x
module io

// exported for test
export let err_invalid_write = err_invalid_write_inner

export let err_whence = err_whence_inner

export let err_offset = err_offset_inner
