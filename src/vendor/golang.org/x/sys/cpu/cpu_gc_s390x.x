// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build gc

// X 0.0.3 — src/vendor/golang.org/x/sys/cpu/cpu_gc_s390x.x
module cpu

import unsafe as _

//x:linkname have_asm_functions vendor/golang.org/x/sys/cpu.haveAsmFunctions
// have_asm_functions reports whether the other functions in this file can
// be safely called.
function have_asm_functions() -> boolean {
    return true
}

// The following feature detection functions are defined in cpu_s390x.s.
// They are likely to be expensive to call so the results should be cached.
extern function stfle() -> FacilityList

//x:linkname km_query vendor/golang.org/x/sys/cpu.kmQuery
extern function km_query() -> QueryResult

//x:linkname kmc_query vendor/golang.org/x/sys/cpu.kmcQuery
extern function kmc_query() -> QueryResult

//x:linkname kmctr_query vendor/golang.org/x/sys/cpu.kmctrQuery
extern function kmctr_query() -> QueryResult

//x:linkname kma_query vendor/golang.org/x/sys/cpu.kmaQuery
extern function kma_query() -> QueryResult

//x:linkname kimd_query vendor/golang.org/x/sys/cpu.kimdQuery
extern function kimd_query() -> QueryResult

//x:linkname klmd_query vendor/golang.org/x/sys/cpu.klmdQuery
extern function klmd_query() -> QueryResult
