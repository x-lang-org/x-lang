// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/const_plan9.go
module syscall

export const O_RDONLY = 0

export const O_WRONLY = 1

export const O_RDWR = 2

export const O_TRUNC = 16

export const O_CLOEXEC = 32

export const O_EXCL = 0x1000

export const MORDER = 0x0003

export const MREPL = 0x0000

export const MBEFORE = 0x0001

export const MAFTER = 0x0002

export const MCREATE = 0x0004

export const MCACHE = 0x0010

export const MMASK = 0x0017

export const RFNAMEG = 1 << 0

export const RFENVG = 1 << 1

export const RFFDG = 1 << 2

export const RFNOTEG = 1 << 3

export const RFPROC = 1 << 4

export const RFMEM = 1 << 5

export const RFNOWAIT = 1 << 6

export const RFCNAMEG = 1 << 10

export const RFCENVG = 1 << 11

export const RFCFDG = 1 << 12

export const RFREND = 1 << 13

export const RFNOMNT = 1 << 14

export const QTDIR = 0x80

export const QTAPPEND = 0x40

export const QTEXCL = 0x20

export const QTMOUNT = 0x10

export const QTAUTH = 0x08

export const QTTMP = 0x04

export const QTFILE = 0x00

export const DMDIR = 0x80000000

export const DMAPPEND = 0x40000000

export const DMEXCL = 0x20000000

export const DMMOUNT = 0x10000000

export const DMAUTH = 0x08000000

export const DMTMP = 0x04000000

export const DMREAD = 0x4

export const DMWRITE = 0x2

export const DMEXEC = 0x1

export const STATMAX = 65535

export const ERRMAX = 128

export const STATFIXLEN = 49
