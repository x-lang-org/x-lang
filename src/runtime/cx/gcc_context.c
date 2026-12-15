// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//go:build unix || windows

#include "libcx.h"

// Releases the cx traceback context.
void _cx_release_context(uintptr_t ctxt) {
	void (*pfn)(struct cxContextArg*);

	pfn = _cx_get_context_function();
	if (ctxt != 0 && pfn != nil) {
		struct cxContextArg arg;

		arg.Context = ctxt;
		(*pfn)(&arg);
	}
}
