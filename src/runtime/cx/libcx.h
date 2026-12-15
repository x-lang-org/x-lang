// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>

#undef nil
#define nil ((void*)0)
#define nelem(x) (sizeof(x)/sizeof((x)[0]))

typedef uint32_t uint32;
typedef uint64_t uint64;
typedef uintptr_t uintptr;

/*
 * The beginning of the per-goroutine structure,
 * as defined in ../pkg/runtime/runtime.h.
 * Just enough to edit these two fields.
 */
typedef struct G G;
struct G
{
	uintptr stacklo;
	uintptr stackhi;
};

/*
 * Arguments to the _cx_thread_start call.
 * Also known to ../pkg/runtime/runtime.h.
 */
typedef struct ThreadStart ThreadStart;
struct ThreadStart
{
	G *g;
	uintptr *tls;
	void (*fn)(void);
};

/*
 * Called by 5c/6c/8c world.
 * Makes a local copy of the ThreadStart and
 * calls _cx_sys_thread_start(ts).
 */
extern void (*_cx_thread_start)(ThreadStart *ts);

/*
 * Creates a new operating system thread without updating any Go state
 * (OS dependent).
 */
extern void (*_cx_sys_thread_create)(void* (*func)(void*));

/*
 * Indicates whether a dummy pthread per-thread variable is allocated.
 */
extern uintptr_t *_cx_pthread_key_created;

/*
 * Creates the new operating system thread (OS, arch dependent).
 */
void _cx_sys_thread_start(ThreadStart *ts);

/*
 * Waits for the Go runtime to be initialized (OS dependent).
 * If runtime.SetCxTraceback is used to set a context function,
 * calls the context function and returns the context value.
 */
uintptr_t _cx_wait_runtime_init_done(void);

/*
 * Get the low and high boundaries of the stack.
 */
void x_cx_getstackbound(uintptr bounds[2]);

/*
 * Calls into the Go tool chain, where all registers are caller save.
 * Called from C, it saves all callee-save registers and calls
 * setg_gcc to set g before calling fn.
 */
void crosscall1(void (*fn)(void), void (*setg_gcc)(void*), void *g);

/*
 * Prints error then calls abort. For linux and android.
 */
void fatalf(const char* format, ...) __attribute__ ((noreturn));

/*
 * The cx traceback callback. See runtime.SetCxTraceback.
 */
struct cxTracebackArg {
	uintptr_t  Context;
	uintptr_t  SigContext;
	uintptr_t* Buf;
	uintptr_t  Max;
};
extern void (*(_cx_get_traceback_function(void)))(struct cxTracebackArg*);

/*
 * The cx context callback. See runtime.SetCxTraceback.
 */
struct cxContextArg {
	uintptr_t Context;
};
extern void (*(_cx_get_context_function(void)))(struct cxContextArg*);

/*
 * The argument for the cx symbolizer callback. See runtime.SetCxTraceback.
 */
struct cxSymbolizerArg {
	uintptr_t   PC;
	const char* File;
	uintptr_t   Lineno;
	const char* Func;
	uintptr_t   Entry;
	uintptr_t   More;
	uintptr_t   Data;
};
extern void (*(_cx_get_symbolizer_function(void)))(struct cxSymbolizerArg*);

/*
 * The argument for x_cx_set_traceback_functions. See runtime.SetCxTraceback.
 */
struct cxSetTracebackFunctionsArg {
	void (*Traceback)(struct cxTracebackArg*);
	void (*Context)(struct cxContextArg*);
	void (*Symbolizer)(struct cxSymbolizerArg*);
};

/*
 * TSAN support.  This is only useful when building with
 *   CX_CFLAGS="-fsanitize=thread" CX_LDFLAGS="-fsanitize=thread" go install
 */
#undef CX_TSAN
#if defined(__has_feature)
# if __has_feature(thread_sanitizer)
#  define CX_TSAN
# endif
#elif defined(__SANITIZE_THREAD__)
# define CX_TSAN
#endif

#ifdef CX_TSAN

// _cx_tsan_acquire tells C/C++ TSAN that we are acquiring a dummy lock. We
// call this when calling from Go to C. This is necessary because TSAN cannot
// see the synchronization in Go. Note that C/C++ code built with TSAN is not
// the same as the Go race detector.
//
// cmd/cx generates calls to _cx_tsan_acquire and _cx_tsan_release. For
// other cx calls, manual calls are required.
//
// These must match the definitions in yesTsanProlog in cmd/cx/out.go.
// In general we should call _cx_tsan_acquire when we enter C code,
// and call _cx_tsan_release when we return to Go code.
//
// This is only necessary when calling code that might be instrumented
// by TSAN, which mostly means system library calls that TSAN intercepts.
//
// See the comment in cmd/cx/out.go for more details.

long long _cx_sync __attribute__ ((common));

extern void __tsan_acquire(void*);
extern void __tsan_release(void*);

__attribute__ ((unused))
static void _cx_tsan_acquire() {
	__tsan_acquire(&_cx_sync);
}

__attribute__ ((unused))
static void _cx_tsan_release() {
	__tsan_release(&_cx_sync);
}

#else // !defined(CX_TSAN)

#define _cx_tsan_acquire()
#define _cx_tsan_release()

#endif // !defined(CX_TSAN)
