// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

#ifdef __CYGWIN__
#error "don't use the cygwin compiler to build native Windows programs; use MinGW instead"
#endif

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <stdio.h>
#include <stdlib.h>

#include "libcx.h"

#define IMAGE_GUARD_SECURITY_COOKIE_UNUSED 0x00000800
// With modern mingw, we can use the normal struct:
//
// const IMAGE_LOAD_CONFIG_DIRECTORY _load_config_used = {
// 	.Size = sizeof(_load_config_used),
// 	.GuardFlags = IMAGE_GUARD_SECURITY_COOKIE_UNUSED
// };
//
// But we support older toolchains, so instead, fix the offsets:
#ifdef _WIN64
const ULONGLONG _load_config_used[40] = {
	sizeof(_load_config_used),
	0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	IMAGE_GUARD_SECURITY_COOKIE_UNUSED
};
#else
const DWORD _load_config_used[48] = {
	sizeof(_load_config_used),
	0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	IMAGE_GUARD_SECURITY_COOKIE_UNUSED
};
#endif

static volatile LONG runtime_init_once_gate = 0;
static volatile LONG runtime_init_once_done = 0;

static CRITICAL_SECTION runtime_init_cs;

static HANDLE runtime_init_wait;
static int runtime_init_done;

// No pthreads on Windows, these are always zero.
uintptr_t x_cx_pthread_key_created;
void (*x_crosscall2_ptr)(void (*fn)(void *), void *, int, size_t);

// Pre-initialize the runtime synchronization objects
void
_cx_preinit_init() {
	 runtime_init_wait = CreateEvent(NULL, TRUE, FALSE, NULL);
	 if (runtime_init_wait == NULL) {
		fprintf(stderr, "runtime: failed to create runtime initialization wait event.\n");
		abort();
	 }

	 InitializeCriticalSection(&runtime_init_cs);
}

// Make sure that the preinit sequence has run.
void
_cx_maybe_run_preinit() {
	 if (!InterlockedExchangeAdd(&runtime_init_once_done, 0)) {
			if (InterlockedIncrement(&runtime_init_once_gate) == 1) {
				 _cx_preinit_init();
				 InterlockedIncrement(&runtime_init_once_done);
			} else {
				 // Decrement to avoid overflow.
				 InterlockedDecrement(&runtime_init_once_gate);
				 while(!InterlockedExchangeAdd(&runtime_init_once_done, 0)) {
						Sleep(0);
				 }
			}
	 }
}

int
_cx_is_runtime_initialized() {
	 int status;

	 EnterCriticalSection(&runtime_init_cs);
	 status = runtime_init_done;
	 LeaveCriticalSection(&runtime_init_cs);
	 return status;
}

uintptr_t
_cx_wait_runtime_init_done(void) {
	void (*pfn)(struct cxContextArg*);

	 _cx_maybe_run_preinit();
	while (!_cx_is_runtime_initialized()) {
			WaitForSingleObject(runtime_init_wait, INFINITE);
	}
	pfn = _cx_get_context_function();
	if (pfn != nil) {
		struct cxContextArg arg;

		arg.Context = 0;
		(*pfn)(&arg);
		return arg.Context;
	}
	return 0;
}

void
x_cx_notify_runtime_init_done(void* dummy) {
	 _cx_maybe_run_preinit();

	 EnterCriticalSection(&runtime_init_cs);
	runtime_init_done = 1;
	 LeaveCriticalSection(&runtime_init_cs);

	 if (!SetEvent(runtime_init_wait)) {
		fprintf(stderr, "runtime: failed to signal runtime initialization complete.\n");
		abort();
	}
}

// The traceback function, used when tracing C calls.
static void (*cx_traceback_function)(struct cxTracebackArg*);

// The context function, used when tracing back C calls into Go.
static void (*cx_context_function)(struct cxContextArg*);

// The symbolizer function, used when symbolizing C frames.
static void (*cx_symbolizer_function)(struct cxSymbolizerArg*);

// Sets the traceback, context, and symbolizer functions. Called from
// runtime.SetCxTraceback.
void x_cx_set_traceback_functions(struct cxSetTracebackFunctionsArg* arg) {
	EnterCriticalSection(&runtime_init_cs);
	cx_traceback_function = arg->Traceback;
	cx_context_function = arg->Context;
	cx_symbolizer_function = arg->Symbolizer;
	LeaveCriticalSection(&runtime_init_cs);
}

// Gets the traceback function to call to trace C calls.
void (*(_cx_get_traceback_function(void)))(struct cxTracebackArg*) {
	void (*ret)(struct cxTracebackArg*);

	EnterCriticalSection(&runtime_init_cs);
	ret = cx_traceback_function;
	LeaveCriticalSection(&runtime_init_cs);
	return ret;
}

// Call the traceback function registered with x_cx_set_traceback_functions.
//
// On other platforms, this coordinates with C/C++ TSAN. On Windows, there is
// no C/C++ TSAN.
void x_cx_call_traceback_function(struct cxTracebackArg* arg) {
	void (*pfn)(struct cxTracebackArg*);

	pfn = _cx_get_traceback_function();
	if (pfn == nil) {
		return;
	}

	(*pfn)(arg);
}

// Gets the context function to call to record the traceback context
// when calling a Go function from C code.
void (*(_cx_get_context_function(void)))(struct cxContextArg*) {
	void (*ret)(struct cxContextArg*);

	EnterCriticalSection(&runtime_init_cs);
	ret = cx_context_function;
	LeaveCriticalSection(&runtime_init_cs);
	return ret;
}

// Gets the symbolizer function to call to symbolize C frames.
void (*(_cx_get_symbolizer_function(void)))(struct cxSymbolizerArg*) {
	void (*ret)(struct cxSymbolizerArg*);

	EnterCriticalSection(&runtime_init_cs);
	ret = cx_symbolizer_function;
	LeaveCriticalSection(&runtime_init_cs);
	return ret;
}

// Call the symbolizer function registered with x_cx_set_symbolizer_functions.
//
// On other platforms, this coordinates with C/C++ TSAN. On Windows, there is
// no C/C++ TSAN.
void x_cx_call_symbolizer_function(struct cxSymbolizerArg* arg) {
	void (*pfn)(struct cxSymbolizerArg*);

	pfn = _cx_get_symbolizer_function();
	if (pfn == nil) {
		return;
	}

	(*pfn)(arg);
}
