// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build gccgo

// X 0.0.3 — src/vendor/golang.org/x/sys/cpu/cpu_gccgo_s390x.x
module cpu

import unsafe as _

//x:linkname have_asm_functions vendor/golang.org/x/sys/cpu.haveAsmFunctions
// have_asm_functions reports whether the other functions in this file can
// be safely called.
function have_asm_functions() -> boolean {
    return false
}

// TODO(mundaym): the following feature detection functions are currently
// stubs. See https://golang.org/cl/162887 for how to fix this.
// They are likely to be expensive to call so the results should be cached.
function stfle() -> FacilityList {
    panic("not implemented for gccgo")
}

//x:linkname km_query vendor/golang.org/x/sys/cpu.kmQuery
function km_query() -> QueryResult {
    panic("not implemented for gccgo")
}

//x:linkname kmc_query vendor/golang.org/x/sys/cpu.kmcQuery
function kmc_query() -> QueryResult {
    panic("not implemented for gccgo")
}

//x:linkname kmctr_query vendor/golang.org/x/sys/cpu.kmctrQuery
function kmctr_query() -> QueryResult {
    panic("not implemented for gccgo")
}

//x:linkname kma_query vendor/golang.org/x/sys/cpu.kmaQuery
function kma_query() -> QueryResult {
    panic("not implemented for gccgo")
}

//x:linkname kimd_query vendor/golang.org/x/sys/cpu.kimdQuery
function kimd_query() -> QueryResult {
    panic("not implemented for gccgo")
}

//x:linkname klmd_query vendor/golang.org/x/sys/cpu.klmdQuery
function klmd_query() -> QueryResult {
    panic("not implemented for gccgo")
}
