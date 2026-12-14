// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build gc

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/cpu_gc_s390x.go
module cpu

import unsafe as _

//go:linkname have_asm_functions golang.org/x/sys/cpu.haveAsmFunctions
// have_asm_functions reports whether the other functions in this file can
// be safely called.
function have_asm_functions() -> boolean {
    return true
}

// The following feature detection functions are defined in cpu_s390x.s.
// They are likely to be expensive to call so the results should be cached.
extern function stfle() -> FacilityList

//go:linkname km_query golang.org/x/sys/cpu.kmQuery
extern function km_query() -> QueryResult

//go:linkname kmc_query golang.org/x/sys/cpu.kmcQuery
extern function kmc_query() -> QueryResult

//go:linkname kmctr_query golang.org/x/sys/cpu.kmctrQuery
extern function kmctr_query() -> QueryResult

//go:linkname kma_query golang.org/x/sys/cpu.kmaQuery
extern function kma_query() -> QueryResult

//go:linkname kimd_query golang.org/x/sys/cpu.kimdQuery
extern function kimd_query() -> QueryResult

//go:linkname klmd_query golang.org/x/sys/cpu.klmdQuery
extern function klmd_query() -> QueryResult
