// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// 
// Input to cgo.
// On a Debian Lenny arm linux distribution:
// 
// cgo -cdefs defs_arm.c >arm/defs.h
// 

// Translated from go1.27.5 src/runtime/defs_arm_linux.go
module runtime

import "C" as c

export const PROT_NONE = c::prot_none

export const PROT_READ = c::prot_read

export const PROT_WRITE = c::prot_write

export const PROT_EXEC = c::prot_exec

export const MAP_ANON = c::map_anonymous

export const MAP_PRIVATE = c::map_private

export const MAP_FIXED = c::map_fixed

export const MADV_DONTNEED = c::madv_dontneed

export const SA_RESTART = c::sa_restart

export const SA_ONSTACK = c::sa_onstack

export const SA_RESTORER = c::sa_restorer

export const SA_SIGINFO = c::sa_siginfo

export const SIGHUP = c::sighup

export const SIGINT = c::sigint

export const SIGQUIT = c::sigquit

export const SIGILL = c::sigill

export const SIGTRAP = c::sigtrap

export const SIGABRT = c::sigabrt

export const SIGBUS = c::sigbus

export const SIGFPE = c::sigfpe

export const SIGKILL = c::sigkill

export const SIGUSR1 = c::sigusr1

export const SIGSEGV = c::sigsegv

export const SIGUSR2 = c::sigusr2

export const SIGPIPE = c::sigpipe

export const SIGALRM = c::sigalrm

export const SIGSTKFLT = c::sigstkflt

export const SIGCHLD = c::sigchld

export const SIGCONT = c::sigcont

export const SIGSTOP = c::sigstop

export const SIGTSTP = c::sigtstp

export const SIGTTIN = c::sigttin

export const SIGTTOU = c::sigttou

export const SIGURG = c::sigurg

export const SIGXCPU = c::sigxcpu

export const SIGXFSZ = c::sigxfsz

export const SIGVTALRM = c::sigvtalrm

export const SIGPROF = c::sigprof

export const SIGWINCH = c::sigwinch

export const SIGIO = c::sigio

export const SIGPWR = c::sigpwr

export const SIGSYS = c::sigsys

export const FPE_INTDIV = c::fpe_intdiv & 0xFFFF

export const FPE_INTOVF = c::fpe_intovf & 0xFFFF

export const FPE_FLTDIV = c::fpe_fltdiv & 0xFFFF

export const FPE_FLTOVF = c::fpe_fltovf & 0xFFFF

export const FPE_FLTUND = c::fpe_fltund & 0xFFFF

export const FPE_FLTRES = c::fpe_fltres & 0xFFFF

export const FPE_FLTINV = c::fpe_fltinv & 0xFFFF

export const FPE_FLTSUB = c::fpe_fltsub & 0xFFFF

export const BUS_ADRALN = c::bus_adraln & 0xFFFF

export const BUS_ADRERR = c::bus_adrerr & 0xFFFF

export const BUS_OBJERR = c::bus_objerr & 0xFFFF

export const SEGV_MAPERR = c::segv_maperr & 0xFFFF

export const SEGV_ACCERR = c::segv_accerr & 0xFFFF

export const ITIMER_REAL = c::itimer_real

export const ITIMER_PROF = c::itimer_prof

export const ITIMER_VIRTUAL = c::itimer_virtual

export type Timespec = c::Struct_timespec

export type StackT = c::Stack_t

export type Sigcontext = c::Struct_sigcontext

export type Ucontext = c::Struct_ucontext

export type Timeval = c::Struct_timeval

export type Itimerval = c::Struct_itimerval

export type Siginfo = c::Struct_xsiginfo

export type Sigaction = c::Struct_xsigaction
