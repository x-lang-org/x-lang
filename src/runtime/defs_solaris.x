// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// 
// Input to cgo.
// 
// GOARCH=amd64 go tool cgo -cdefs defs_solaris.go >defs_solaris_amd64.h
// 

// Translated from go1.27.5 src/runtime/defs_solaris.go
module runtime

import "C" as c

export const EINTR = c::eintr

export const EBADF = c::ebadf

export const EFAULT = c::efault

export const EAGAIN = c::eagain

export const EBUSY = c::ebusy

export const ETIME = c::etime

export const ETIMEDOUT = c::etimedout

export const EWOULDBLOCK = c::ewouldblock

export const EINPROGRESS = c::einprogress

export const PROT_NONE = c::prot_none

export const PROT_READ = c::prot_read

export const PROT_WRITE = c::prot_write

export const PROT_EXEC = c::prot_exec

export const MAP_ANON = c::map_anon

export const MAP_PRIVATE = c::map_private

export const MAP_FIXED = c::map_fixed

export const MADV_DONTNEED = c::madv_dontneed

export const MADV_FREE = c::madv_free

export const SA_SIGINFO = c::sa_siginfo

export const SA_RESTART = c::sa_restart

export const SA_ONSTACK = c::sa_onstack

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

const SC_NPROCESSORS_ONLN = c::sc_nprocessors_onln

export const PTHREAD_CREATE_DETACHED = c::pthread_create_detached

export const FORK_NOSIGCHLD = c::fork_nosigchld

export const FORK_WAITPID = c::fork_waitpid

export const MAXHOSTNAMELEN = c::maxhostnamelen

export const O_WRONLY = c::o_wronly

export const O_NONBLOCK = c::o_nonblock

export const O_CREAT = c::o_creat

export const O_TRUNC = c::o_trunc

export const O_CLOEXEC = c::o_cloexec

export const POLLIN = c::pollin

export const POLLOUT = c::pollout

export const POLLHUP = c::pollhup

export const POLLERR = c::pollerr

export const PORT_SOURCE_FD = c::port_source_fd

export const PORT_SOURCE_ALERT = c::port_source_alert

export const PORT_ALERT_UPDATE = c::port_alert_update

export type SemT = c::Sem_t

export type Sigset = c::Sigset_t

export type StackT = c::Stack_t

export type Siginfo = c::Siginfo_t

export type Sigaction = c::Struct_sigaction

export type Fpregset = c::Fpregset_t

export type Mcontext = c::Mcontext_t

export type Ucontext = c::Ucontext_t

export type Timespec = c::Struct_timespec

export type Timeval = c::Struct_timeval

export type Itimerval = c::Struct_itimerval

export type PortEvent = c::Port_event_t

export type Pthread = c::Pthread_t

export type PthreadAttr = c::Pthread_attr_t

// depends on Timespec, must appear below
export type Stat = c::Struct_stat
