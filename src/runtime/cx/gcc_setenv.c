// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//go:build unix

#include "libcx.h"

#include <stdlib.h>

/* Stub for calling setenv */
void
x_cx_setenv(char **arg)
{
	_cx_tsan_acquire();
	setenv(arg[0], arg[1], 1);
	_cx_tsan_release();
}

/* Stub for calling unsetenv */
void
x_cx_unsetenv(char **arg)
{
	_cx_tsan_acquire();
	unsetenv(arg[0]);
	_cx_tsan_release();
}
