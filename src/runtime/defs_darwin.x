// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// 
// Input to cgo.
// 
// GOARCH=amd64 go tool cgo -cdefs defs_darwin.go >defs_darwin_amd64.h
// 

// Translated from go1.27.5 src/runtime/defs_darwin.go
module runtime

import "C" as c

export const EINTR = c::eintr

export const EFAULT = c::efault

export const EAGAIN = c::eagain

export const ETIMEDOUT = c::etimedout

export const PROT_NONE = c::prot_none

export const PROT_READ = c::prot_read

export const PROT_WRITE = c::prot_write

export const PROT_EXEC = c::prot_exec

export const MAP_ANON = c::map_anon

export const MAP_PRIVATE = c::map_private

export const MAP_FIXED = c::map_fixed

export const MADV_DONTNEED = c::madv_dontneed

export const MADV_FREE = c::madv_free

export const MADV_FREE_REUSABLE = c::madv_free_reusable

export const MADV_FREE_REUSE = c::madv_free_reuse

export const SA_SIGINFO = c::sa_siginfo

export const SA_RESTART = c::sa_restart

export const SA_ONSTACK = c::sa_onstack

export const SA_USERTRAMP = c::sa_usertramp

export const SA_64_REGSET = c::sa_64_regset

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

export const PTHREAD_CREATE_DETACHED = c::pthread_create_detached

export const F_GETFL = c::f_getfl

export const F_SETFL = c::f_setfl

export const O_WRONLY = c::o_wronly

export const O_NONBLOCK = c::o_nonblock

export const O_CREAT = c::o_creat

export const O_TRUNC = c::o_trunc

export const VM_REGION_BASIC_INFO_COUNT_64 = c::vm_region_basic_info_count_64

export const VM_REGION_BASIC_INFO_64 = c::vm_region_basic_info_64

export type StackT = c::Struct_sigaltstack

export type Sighandler = c::Union___sigaction_u

export type Sigaction = c::Struct___sigaction

export type Usigaction = c::Struct_sigaction

export type Sigset = c::Sigset_t

export type Sigval = c::Union_sigval

export type Siginfo = c::Siginfo_t

export type Timeval = c::Struct_timeval

export type Itimerval = c::Struct_itimerval

export type Timespec = c::Struct_timespec

export type FPControl = c::Struct_fp_control

export type FPStatus = c::Struct_fp_status

export type RegMMST = c::Struct_mmst_reg

export type RegXMM = c::Struct_xmm_reg

export type Regs64 = c::Struct_x86_thread_state64

export type FloatState64 = c::Struct_x86_float_state64

export type ExceptionState64 = c::Struct_x86_exception_state64

export type Mcontext64 = c::Struct_mcontext64

export type Regs32 = c::Struct_i386_thread_state

export type FloatState32 = c::Struct_i386_float_state

export type ExceptionState32 = c::Struct_i386_exception_state

export type Mcontext32 = c::Struct_mcontext32

export type Ucontext = c::Struct_ucontext

export type Kevent = c::Struct_kevent

export type Pthread = c::Pthread_t

export type PthreadAttr = c::Pthread_attr_t

export type PthreadMutex = c::Pthread_mutex_t

export type PthreadMutexAttr = c::Pthread_mutexattr_t

export type PthreadCond = c::Pthread_cond_t

export type PthreadCondAttr = c::Pthread_condattr_t

export type MachTimebaseInfo = c::Mach_timebase_info_data_t

export type MachPort = c::Mach_port_t

export type MachVMMapRead = c::Vm_map_read_t

export type MachVMAddress = c::Mach_vm_address_t

export type MachVMSize = c::Mach_vm_size_t

export type MachVMRegionFlavour = c::Vm_region_flavor_t

export type MachVMRegionInfo = c::Vm_region_info_t

export type MachMsgTypeNumber = c::Mach_msg_type_number_t
