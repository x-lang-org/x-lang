// Derived from Inferno utils/6l/l.h and related files.
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/l.h
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
//	Portions Copyright © 2009 The Go Authors. All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

// Translated from go1.27.5 src/cmd/internal/objabi/symkind.go
module objabi

// A SymKind describes the kind of memory represented by a symbol.
export type SymKind = uint8

// An otherwise invalid zero value for the type
export const SXXX: SymKind = 0

// Executable instructions
export const STEXT: SymKind = 1

export const STEXTFIPS: SymKind = 2

// Read only static data
export const SRODATA: SymKind = 3

export const SRODATAFIPS: SymKind = 4

// Static data that does not contain any pointers
export const SNOPTRDATA: SymKind = 5

export const SNOPTRDATAFIPS: SymKind = 6

// Static data
export const SDATA: SymKind = 7

export const SDATAFIPS: SymKind = 8

// Statically data that is initially all 0s
export const SBSS: SymKind = 9

// Statically data that is initially all 0s and does not contain pointers
export const SNOPTRBSS: SymKind = 10

// Thread-local data that is initially all 0s
export const STLSBSS: SymKind = 11

// Debugging data
export const SDWARFCUINFO: SymKind = 12

export const SDWARFCONST: SymKind = 13

export const SDWARFFCN: SymKind = 14

export const SDWARFABSFCN: SymKind = 15

export const SDWARFTYPE: SymKind = 16

export const SDWARFVAR: SymKind = 17

export const SDWARFRANGE: SymKind = 18

export const SDWARFLOC: SymKind = 19

export const SDWARFLINES: SymKind = 20

export const SDWARFADDR: SymKind = 21

// Coverage instrumentation counter for libfuzzer.
export const SLIBFUZZER_8_BIT_COUNTER: SymKind = 22

// Coverage instrumentation counter, aux variable for cmd/cover
export const SCOVERAGE_COUNTER: SymKind = 23

export const SCOVERAGE_AUXVAR: SymKind = 24

export const SSEHUNWINDINFO: SymKind = 25

// SymKind.is_text reports whether t is one of the text kinds.
export function (t: SymKind).is_text() -> boolean {
    return t == STEXT or t == STEXTFIPS
}

// SymKind.is_data reports whether t is one of the DATA kinds (SDATA or SDATAFIPS,
// excluding NOPTRDATA, RODATA, BSS, and so on).
export function (t: SymKind).is_data() -> boolean {
    return t == SDATA or t == SDATAFIPS
}

// SymKind.is_fips reports whether t is one fo the FIPS kinds.
export function (t: SymKind).is_fips() -> boolean {
    return t == STEXTFIPS or t == SRODATAFIPS or t == SNOPTRDATAFIPS or t == SDATAFIPS
}
