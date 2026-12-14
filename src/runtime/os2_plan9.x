// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Plan 9-specific system calls

// Translated from go1.27.5 src/runtime/os2_plan9.go
module runtime

const OREAD = 0

const OWRITE = 1

const ORDWR = 2

const OEXEC = 3

const OTRUNC = 16

const OCEXEC = 32

const ORCLOSE = 64

const OEXCL = 0x1000

const RFNAMEG = 1 << 0

const RFENVG = 1 << 1

const RFFDG = 1 << 2

const RFNOTEG = 1 << 3

const RFPROC = 1 << 4

const RFMEM = 1 << 5

const RFNOWAIT = 1 << 6

const RFCNAMEG = 1 << 10

const RFCENVG = 1 << 11

const RFCFDG = 1 << 12

const RFREND = 1 << 13

const RFNOMNT = 1 << 14

const NCONT = 0

const NDFLT = 1

type Uinptr = Plink

struct Tos {
    prof: struct { pp: &Plink, next: &Plink, last: &Plink, first: &Plink, pid: uint32, what: uint32 },
    cyclefreq: uint64,
    kcycles: int64,
    pcycles: int64,
    pid: uint32,
    clock: uint32,
}

const NSIG = 14

const ERRMAX = 128

// Notes in runtime·sigtab that are handled by runtime·sigpanic.
const SIGRFAULT = 2

const SIGWFAULT = 3

const SIGINTDIV = 4

const SIGFLOAT = 5

const SIGTRAP = 6

const SIGPROF = 0

const SIGQUIT = 0
