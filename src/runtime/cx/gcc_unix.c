// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//go:build unix

#include "libcx.h"
#include "libcx_unix.h"

// Platform-specific hooks.
void (*x_cx_inittls)(void **tlsg, void **tlsbase) __attribute__((weak));
void (*x_cx_threadentry_platform)(void) __attribute__((weak));

static void (*setg_gcc)(void*);

// _cx_set_stacklo sets g->stacklo based on the stack size.
// This is common code called from x_cx_init, which is itself
// called by rt0_go in the runtime package.
static void
_cx_set_stacklo(G *g)
{
	uintptr bounds[2];

	x_cx_getstackbound(bounds);

	g->stacklo = bounds[0];

	// Sanity check the results now, rather than getting a
	// morestack on g0 crash.
	if (g->stacklo >= g->stackhi) {
		fprintf(stderr, "runtime/cx: bad stack bounds: lo=%p hi=%p\n", (void*)(g->stacklo), (void*)(g->stackhi));
		abort();
	}
}

void
x_cx_init(G *g, void (*setg)(void*), void **tlsg, void **tlsbase)
{
	setg_gcc = setg;
	_cx_set_stacklo(g);

	if (x_cx_inittls) {
		x_cx_inittls(tlsg, tlsbase);
	}
}

void*
threadentry(void *v)
{
	ThreadStart ts;

	ts = *(ThreadStart*)v;
	_cx_tsan_acquire();
	free(v);
	_cx_tsan_release();

	if (x_cx_threadentry_platform != NULL) {
		x_cx_threadentry_platform();
	}

	crosscall1(ts.fn, setg_gcc, ts.g);
	return NULL;
}
