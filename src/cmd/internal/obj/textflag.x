// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file defines flags attached to various functions
// and data objects. The compilers, assemblers, and linker must
// all agree on these values.

// Translated from go1.27.5 src/cmd/internal/obj/textflag.go
module obj

// Don't profile the marked routine.
// Deprecated: Not implemented, do not use.
export const NOPROF = 1

// It is ok for the linker to get multiple of these symbols. It will
// pick one of the duplicates to use.
export const DUPOK = 2

// Don't insert stack check preamble.
export const NOSPLIT = 4

// Put this data in a read-only section.
export const RODATA = 8

// This data contains no pointers.
export const NOPTR = 16

// This is a wrapper function and should not count as
// disabling 'recover' or appear in tracebacks by default.
export const WRAPPER = 32

// This function uses its incoming context register.
export const NEEDCTXT = 64

// When passed to objw.Global, causes Local to be set to true on the LSym it creates.
export const LOCAL = 128

// Allocate a word of thread local storage and store the offset from the
// thread local base to the thread local storage in this variable.
export const TLSBSS = 256

// Do not insert instructions to allocate a stack frame for this function.
// Only valid on functions that declare a frame size of 0.
export const NOFRAME = 512

// Function can call reflect.Type.Method or reflect.Type.MethodByName.
export const REFLECTMETHOD = 1024

// Function is the outermost frame of the call stack. Call stack unwinders
// should stop at this function.
export const TOPFRAME = 2048

// Function is an ABI wrapper.
export const ABIWRAPPER = 4096

// Function is a compiler-generated package init function.
export const PKGINIT = 8192
