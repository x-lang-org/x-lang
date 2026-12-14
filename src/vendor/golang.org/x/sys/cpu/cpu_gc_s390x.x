// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build gc

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/cpu_gc_s390x.go
module cpu

// have_asm_functions reports whether the other functions in this file can
// be safely called.
function have_asm_functions() -> boolean {
    return true
}

// The following feature detection functions are defined in cpu_s390x.s.
// They are likely to be expensive to call so the results should be cached.
extern function stfle() -> FacilityList

extern function km_query() -> QueryResult

extern function kmc_query() -> QueryResult

extern function kmctr_query() -> QueryResult

extern function kma_query() -> QueryResult

extern function kimd_query() -> QueryResult

extern function klmd_query() -> QueryResult
