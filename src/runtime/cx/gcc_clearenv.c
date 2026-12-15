// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//go:build linux

#include "libcx.h"

#include <stdlib.h>

/* Stub for calling clearenv */
void
x_cx_clearenv(void **env __attribute__((unused)))
{
	_cx_tsan_acquire();
	clearenv();
	_cx_tsan_release();
}
