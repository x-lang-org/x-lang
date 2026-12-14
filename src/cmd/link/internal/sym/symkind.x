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

// Translated from go1.27.5 src/cmd/link/internal/sym/symkind.go
module sym

import cmd.internal.objabi

// A SymKind describes the kind of memory represented by a symbol.
export type SymKind = uint8

// An otherwise invalid zero value for the type.
export const SXXX: SymKind = 0

// The text segment, containing executable instructions.
export const STEXT: SymKind = 1

export const STEXTFIPSSTART: SymKind = 2

export const STEXTFIPS: SymKind = 3

export const STEXTFIPSEND: SymKind = 4

export const STEXTEND: SymKind = 5

export const SELFRXSECT: SymKind = 6

export const SMACHOPLT: SymKind = 7

// Read-only, non-executable, unrelocated segment.
export const SSTRING: SymKind = 8

export const SGOSTRING: SymKind = 9

export const SGCBITS: SymKind = 10

export const SRODATA: SymKind = 11

export const SRODATAFIPSSTART: SymKind = 12

export const SRODATAFIPS: SymKind = 13

export const SRODATAFIPSEND: SymKind = 14

export const SRODATAEND: SymKind = 15

export const SPCLNTAB: SymKind = 16

export const SELFROSECT: SymKind = 17

// Read-only, non-executable, dynamically relocatable segment.
// This segment holds read-only data that contains pointers to
// other parts of the program. When generating a position
// independent executable or a shared library, these sections
// are "relro", meaning that they start as writable, and are
// changed to be read-only after dynamic relocations are applied.
// When no dynamic relocations are required, as when generating
// an executable that is not position independent, this is just
// part of the normal read-only segment.
export const SRODATARELRO: SymKind = 18

export const STYPE: SymKind = 19

export const SGOFUNC: SymKind = 20

export const SELFRELROSECT: SymKind = 21

export const SMACHORELROSECT: SymKind = 22

// Allocated writable segment.
export const S_FIRST_WRITABLE: SymKind = 23

export const SBUILDINFO: SymKind = 24

export const SFIPSINFO: SymKind = 25

export const SELFSECT: SymKind = 26

export const SMACHO: SymKind = 27

export const SWINDOWS: SymKind = 28

export const SMODULEDATA: SymKind = 29

export const SELFGOT: SymKind = 30

export const SMACHOGOT: SymKind = 31

export const SNOPTRDATA: SymKind = 32

export const SNOPTRDATAFIPSSTART: SymKind = 33

export const SNOPTRDATAFIPS: SymKind = 34

export const SNOPTRDATAFIPSEND: SymKind = 35

export const SNOPTRDATAEND: SymKind = 36

export const SINITARR: SymKind = 37

export const SDATA: SymKind = 38

export const SDATAFIPSSTART: SymKind = 39

export const SDATAFIPS: SymKind = 40

export const SDATAFIPSEND: SymKind = 41

export const SDATAEND: SymKind = 42

export const SXCOFFTOC: SymKind = 43

// Allocated zero-initialized segment.
export const SBSS: SymKind = 44

export const SNOPTRBSS: SymKind = 45

export const SGCMASK: SymKind = 46

export const SLIBFUZZER_8_BIT_COUNTER: SymKind = 47

export const SCOVERAGE_COUNTER: SymKind = 48

export const SCOVERAGE_AUXVAR: SymKind = 49

export const STLSBSS: SymKind = 50

// Unallocated segment.
export const S_FIRST_UNALLOCATED: SymKind = 51

export const SXREF: SymKind = 52

export const SMACHOSYMSTR: SymKind = 53

export const SMACHOSYMTAB: SymKind = 54

export const SMACHOINDIRECTPLT: SymKind = 55

export const SMACHOINDIRECTGOT: SymKind = 56

export const SDYNIMPORT: SymKind = 57

export const SHOSTOBJ: SymKind = 58

export const SUNDEFEXT: SymKind = 59

// Unallocated DWARF debugging segment.
export const SDWARFSECT: SymKind = 60

// DWARF symbol types created by compiler or linker.
export const SDWARFCUINFO: SymKind = 61

export const SDWARFCONST: SymKind = 62

export const SDWARFFCN: SymKind = 63

export const SDWARFABSFCN: SymKind = 64

export const SDWARFTYPE: SymKind = 65

export const SDWARFVAR: SymKind = 66

export const SDWARFRANGE: SymKind = 67

export const SDWARFLOC: SymKind = 68

export const SDWARFLINES: SymKind = 69

export const SDWARFADDR: SymKind = 70

// SEH symbol types. These are probably allocated at run time.
export const SSEHUNWINDINFO: SymKind = 71

export const SSEHSECT: SymKind = 72

// abi_sym_kind_to_sym_kind maps values read from object files (which are
// of type cmd/internal/objabi.SymKind) to values of type SymKind.
export let abi_sym_kind_to_sym_kind: [SymKind; 26] = [
    SXXX, STEXT, STEXTFIPS, SRODATA, SRODATAFIPS, SNOPTRDATA, SNOPTRDATAFIPS, SDATA, SDATAFIPS,
    SBSS, SNOPTRBSS, STLSBSS, SDWARFCUINFO, SDWARFCONST, SDWARFFCN, SDWARFABSFCN, SDWARFTYPE,
    SDWARFVAR, SDWARFRANGE, SDWARFLOC, SDWARFLINES, SDWARFADDR, SLIBFUZZER_8_BIT_COUNTER,
    SCOVERAGE_COUNTER, SCOVERAGE_AUXVAR, SSEHUNWINDINFO
]

// read_only are the symbol kinds that form read-only sections
// that never require runtime relocations.
export let read_only: [SymKind] = [SSTRING, SGOSTRING, SGCBITS, SRODATA, SRODATAFIPSSTART, SRODATAFIPS, SRODATAFIPSEND, SRODATAEND]

// SymKind.is_text returns true if t is a text type.
export function (t: SymKind).is_text() -> boolean {
    return STEXT <= t and t <= STEXTEND
}

// SymKind.is_data_inner returns true if t is any kind of data type.
export function (t: SymKind).is_data_inner() -> boolean {
    return SNOPTRDATA <= t and t <= SNOPTRBSS
}

// SymKind.is_data returns true if t is one of the SDATA types.
export function (t: SymKind).is_data() -> boolean {
    return SDATA <= t and t <= SDATAEND
}

// SymKind.is_rodata returns true if t is one of the SRODATA types.
export function (t: SymKind).is_rodata() -> boolean {
    return SRODATA <= t and t <= SRODATAEND
}

// SymKind.is_noptrdata returns true if t is one of the SNOPTRDATA types.
export function (t: SymKind).is_noptrdata() -> boolean {
    return SNOPTRDATA <= t and t <= SNOPTRDATAEND
}

export function (t: SymKind).is_dwarf() -> boolean {
    return SDWARFSECT <= t and t <= SDWARFADDR
}
