// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// TODO: This file contains the special casing rules for Turkish and Azeri only.
// It should encompass all the languages with special casing rules
// and be generated automatically, but that requires some API
// development first.

// Translated from go1.27.5 src/unicode/casetables.go
module unicode

export let turkish_case: SpecialCase = turkish_case_inner

let turkish_case_inner: SpecialCase = [CaseRange { lo: 0x0049, hi: 0x0049, delta: D { 0, 0x131 - 0x49, 0 } }, CaseRange { lo: 0x0069, hi: 0x0069, delta: D { 0x130 - 0x69, 0, 0x130 - 0x69 } }, CaseRange { lo: 0x0130, hi: 0x0130, delta: D { 0, 0x69 - 0x130, 0 } }, CaseRange { lo: 0x0131, hi: 0x0131, delta: D { 0x49 - 0x131, 0, 0x49 - 0x131 } }]

export let azeri_case: SpecialCase = turkish_case_inner
