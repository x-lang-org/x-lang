// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/pkgbits/reloc.go
module pkgbits

// A SectionKind indicates a section, as well as the ordering of sections within
// unified export data. Any object given a dedicated section can be referred to
// via a section / index pair (and thus dereferenced) in other sections.
export type SectionKind = int32

export const SECTION_STRING: SectionKind = 0

export const SECTION_META: SectionKind = 1

export const SECTION_POS_BASE: SectionKind = 2

export const SECTION_PKG: SectionKind = 3

export const SECTION_NAME: SectionKind = 4

export const SECTION_TYPE: SectionKind = 5

export const SECTION_OBJ: SectionKind = 6

export const SECTION_OBJ_EXT: SectionKind = 7

export const SECTION_OBJ_DICT: SectionKind = 8

export const SECTION_BODY: SectionKind = 9

const NUM_RELOCS = 10

// An Index represents a bitstream element index *within* (i.e., relative to) a
// particular section.
export type Index = int32

// An AbsElemIdx, or absolute element index, is an index into the elements
// that is not relative to some other index.
export alias AbsElemIdx = uint32

// TODO(markfreeman): Make this its own type.
// A RelElemIdx, or relative element index, is an index into the elements
// relative to some other index, such as the start of a section.
export alias RelElemIdx = Index

// A RefTableEntry is an entry in an element's reference table. All
// elements are preceded by a reference table which provides locations
// for referenced elements.
export struct RefTableEntry {
    export kind: SectionKind,
    export idx: RelElemIdx,
}

export const PUBLIC_ROOT_IDX: RelElemIdx = 0

export const PRIVATE_ROOT_IDX: RelElemIdx = 1
