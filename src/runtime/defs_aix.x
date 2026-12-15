// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build ignore
// 
// Input to cgo -godefs
// GOARCH=ppc64 go tool cgo -godefs defs_aix.go > defs_aix_ppc64_tmp.go
// 
// This is only a helper to create defs_aix_ppc64.go
// Go runtime functions require the "linux" name of fields (ss_sp, si_addr, etc)
// However, AIX structures don't provide such names and must be modified.
// 
// TODO(aix): create a script to automatise defs_aix creation.
// 
// Modifications made:
// - sigset replaced by a [4]uint64 array
// - add sigset_all variable
// - siginfo.si_addr uintptr instead of *byte
// - add (*timeval) set_usec
// - stackt.ss_sp uintptr instead of *byte
// - stackt.ss_size uintptr instead of uint64
// - sigcontext.sc_jmpbuf context64 instead of jumbuf
// - ucontext.__extctx is a uintptr because we don't need extctx struct
// - ucontext.uc_mcontext: replace jumbuf structure by context64 structure
// - sigaction.sa_handler represents union field as both are uintptr
// - tstate.* replace *byte by uintptr
// 
// 
// 

// X 0.0.1 — src/runtime/defs_aix.x
module runtime

import "C" as c

const EPERM = c::eperm

const ENOENT = c::enoent

const EINTR = c::eintr

const EAGAIN = c::eagain

const ENOMEM_inner = c::enomem

const EACCES = c::eacces

const EFAULT = c::efault

const EINVAL = c::einval

const ETIMEDOUT = c::etimedout

const PROT_NONE = c::prot_none

const PROT_READ = c::prot_read

const PROT_WRITE = c::prot_write

const PROT_EXEC = c::prot_exec

const MAP_ANON_inner = c::map_anonymous

const MAP_PRIVATE_inner = c::map_private

const MAP_FIXED_inner = c::map_fixed

const MADV_DONTNEED = c::madv_dontneed

const SIGHUP = c::sighup

const SIGINT = c::sigint

const SIGQUIT = c::sigquit

const SIGILL = c::sigill

const SIGTRAP = c::sigtrap

const SIGABRT = c::sigabrt

const SIGBUS = c::sigbus

const SIGFPE = c::sigfpe

const SIGKILL = c::sigkill

const SIGUSR1 = c::sigusr1

const SIGSEGV = c::sigsegv

const SIGUSR2 = c::sigusr2

const SIGPIPE = c::sigpipe

const SIGALRM = c::sigalrm

const SIGCHLD = c::sigchld

const SIGCONT = c::sigcont

const SIGSTOP = c::sigstop

const SIGTSTP = c::sigtstp

const SIGTTIN = c::sigttin

const SIGTTOU = c::sigttou

const SIGURG = c::sigurg

const SIGXCPU = c::sigxcpu

const SIGXFSZ = c::sigxfsz

const SIGVTALRM = c::sigvtalrm

const SIGPROF = c::sigprof

const SIGWINCH = c::sigwinch

const SIGIO = c::sigio

const SIGPWR = c::sigpwr

const SIGSYS = c::sigsys

const SIGTERM = c::sigterm

const SIGEMT = c::sigemt

const SIGWAITING = c::sigwaiting

const FPE_INTDIV = c::fpe_intdiv

const FPE_INTOVF = c::fpe_intovf

const FPE_FLTDIV = c::fpe_fltdiv

const FPE_FLTOVF = c::fpe_fltovf

const FPE_FLTUND = c::fpe_fltund

const FPE_FLTRES = c::fpe_fltres

const FPE_FLTINV = c::fpe_fltinv

const FPE_FLTSUB = c::fpe_fltsub

const BUS_ADRALN = c::bus_adraln

const BUS_ADRERR = c::bus_adrerr

const BUS_OBJERR = c::bus_objerr

const SEGV_MAPERR = c::segv_maperr

const SEGV_ACCERR = c::segv_accerr

const ITIMER_REAL = c::itimer_real

const ITIMER_VIRTUAL = c::itimer_virtual

const ITIMER_PROF = c::itimer_prof

const O_RDONLY = c::o_rdonly

const O_WRONLY_inner = c::o_wronly

const O_NONBLOCK = c::o_nonblock

const O_CREAT_inner = c::o_creat

const O_TRUNC_inner = c::o_trunc

const SS_DISABLE = c::ss_disable

const SI_USER = c::si_user

const SIG_BLOCK = c::sig_block

const SIG_UNBLOCK = c::sig_unblock

const SIG_SETMASK = c::sig_setmask

const SA_SIGINFO = c::sa_siginfo

const SA_RESTART = c::sa_restart

const SA_ONSTACK = c::sa_onstack

const PTHREAD_CREATE_DETACHED = c::pthread_create_detached

const SC_PAGE_SIZE = c::sc_page_size

const SC_NPROCESSORS_ONLN = c::sc_nprocessors_onln

const F_SETFL = c::f_setfl

const F_GETFD = c::f_getfd

const F_GETFL = c::f_getfl

type Sigset = c::Sigset_t

type Siginfo_inner = c::Siginfo_t

type Timespec = c::Struct_timespec

type Timestruc = c::Struct_timestruc_t

type Timeval = c::Struct_timeval

type Itimerval = c::Struct_itimerval

type Stackt = c::Stack_t

type Sigcontext = c::Struct_sigcontext

type Ucontext = c::Ucontext_t

type Ctype_struct___extctx = uint64

type Jmpbuf = c::Struct___jmpbuf

type Context64 = c::Struct___context64

type Sigactiont = c::Struct_sigaction

type Tstate = c::Struct_tstate

type Rusage = c::Struct_rusage

type Pthread = c::Pthread_t

type Pthread_attr = c::Pthread_attr_t

type Semt = c::Sem_t
