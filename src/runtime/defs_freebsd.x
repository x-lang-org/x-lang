// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// 
// Input to cgo.
// 
// GOARCH=amd64 go tool cgo -cdefs defs_freebsd.go >defs_freebsd_amd64.h
// GOARCH=386 go tool cgo -cdefs defs_freebsd.go >defs_freebsd_386.h
// GOARCH=arm go tool cgo -cdefs defs_freebsd.go >defs_freebsd_arm.h
// 

// Translated from go1.27.5 src/runtime/defs_freebsd.go
module runtime

import "C" as c

const NBBY = c::nbby

const CTL_MAXNAME = c::ctl_maxname

const CPU_LEVEL_WHICH = c::cpu_level_which

const CPU_WHICH_PID = c::cpu_which_pid

export const EINTR = c::eintr

export const EFAULT = c::efault

export const EAGAIN = c::eagain

export const ETIMEDOUT = c::etimedout

export const O_WRONLY = c::o_wronly

export const O_NONBLOCK = c::o_nonblock

export const O_CREAT = c::o_creat

export const O_TRUNC = c::o_trunc

export const O_CLOEXEC = c::o_cloexec

export const PROT_NONE = c::prot_none

export const PROT_READ = c::prot_read

export const PROT_WRITE = c::prot_write

export const PROT_EXEC = c::prot_exec

export const MAP_ANON = c::map_anon

export const MAP_SHARED = c::map_shared

export const MAP_PRIVATE = c::map_private

export const MAP_FIXED = c::map_fixed

export const MADV_DONTNEED = c::madv_dontneed

export const MADV_FREE = c::madv_free

export const SA_SIGINFO = c::sa_siginfo

export const SA_RESTART = c::sa_restart

export const SA_ONSTACK = c::sa_onstack

export const CLOCK_MONOTONIC = c::clock_monotonic

export const CLOCK_REALTIME = c::clock_realtime

export const UMTX_OP_WAIT_UINT = c::umtx_op_wait_uint

export const UMTX_OP_WAIT_UINT_PRIVATE = c::umtx_op_wait_uint_private

export const UMTX_OP_WAKE = c::umtx_op_wake

export const UMTX_OP_WAKE_PRIVATE = c::umtx_op_wake_private

export const SIGHUP = c::sighup

export const SIGINT = c::sigint

export const SIGQUIT = c::sigquit

export const SIGILL = c::sigill

export const SIGTRAP = c::sigtrap

export const SIGABRT = c::sigabrt

export const SIGEMT = c::sigemt

export const SIGFPE = c::sigfpe

export const SIGKILL = c::sigkill

export const SIGBUS = c::sigbus

export const SIGSEGV = c::sigsegv

export const SIGSYS = c::sigsys

export const SIGPIPE = c::sigpipe

export const SIGALRM = c::sigalrm

export const SIGTERM = c::sigterm

export const SIGURG = c::sigurg

export const SIGSTOP = c::sigstop

export const SIGTSTP = c::sigtstp

export const SIGCONT = c::sigcont

export const SIGCHLD = c::sigchld

export const SIGTTIN = c::sigttin

export const SIGTTOU = c::sigttou

export const SIGIO = c::sigio

export const SIGXCPU = c::sigxcpu

export const SIGXFSZ = c::sigxfsz

export const SIGVTALRM = c::sigvtalrm

export const SIGPROF = c::sigprof

export const SIGWINCH = c::sigwinch

export const SIGINFO = c::siginfo

export const SIGUSR1 = c::sigusr1

export const SIGUSR2 = c::sigusr2

export const FPE_INTDIV = c::fpe_intdiv

export const FPE_INTOVF = c::fpe_intovf

export const FPE_FLTDIV = c::fpe_fltdiv

export const FPE_FLTOVF = c::fpe_fltovf

export const FPE_FLTUND = c::fpe_fltund

export const FPE_FLTRES = c::fpe_fltres

export const FPE_FLTINV = c::fpe_fltinv

export const FPE_FLTSUB = c::fpe_fltsub

export const BUS_ADRALN = c::bus_adraln

export const BUS_ADRERR = c::bus_adrerr

export const BUS_OBJERR = c::bus_objerr

export const SEGV_MAPERR = c::segv_maperr

export const SEGV_ACCERR = c::segv_accerr

export const ITIMER_REAL = c::itimer_real

export const ITIMER_VIRTUAL = c::itimer_virtual

export const ITIMER_PROF = c::itimer_prof

export const EV_ADD = c::ev_add

export const EV_DELETE = c::ev_delete

export const EV_ENABLE = c::ev_enable

export const EV_DISABLE = c::ev_disable

export const EV_CLEAR = c::ev_clear

export const EV_RECEIPT = c::ev_receipt

export const EV_ERROR = c::ev_error

export const EV_EOF = c::ev_eof

export const EVFILT_READ = c::evfilt_read

export const EVFILT_WRITE = c::evfilt_write

export const EVFILT_USER = c::evfilt_user

export const NOTE_TRIGGER = c::note_trigger

export type Rtprio = c::Struct_rtprio

export type ThrParam = c::Struct_thr_param

export type Sigset = c::Struct___sigset

export type StackT = c::Stack_t

export type Siginfo = c::Siginfo_t

export type Mcontext = c::Mcontext_t

export type Ucontext = c::Ucontext_t

export type Timespec = c::Struct_timespec

export type Timeval = c::Struct_timeval

export type Itimerval = c::Struct_itimerval

export type Umtx_time = c::Struct__umtx_time

export type KeventT = c::Struct_kevent

type Bintime = c::Struct_bintime

type VdsoTimehands = c::Struct_vdso_timehands

type VdsoTimekeep = c::Struct_vdso_timekeep

const VDSO_TK_VER_CURR = c::vdso_tk_ver_curr

const VDSO_TIMEHANDS_SIZE = c::sizeof_struct_vdso_timehands

const VDSO_TIMEKEEP_SIZE = c::sizeof_struct_vdso_timekeep
