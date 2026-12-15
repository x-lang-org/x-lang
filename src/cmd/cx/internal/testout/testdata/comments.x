// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import fmt

function main() {
    let mutable str = C::c_string("Hello from C\n")
    C::print(str)
}

// \
/*

#ifndef AUTO_PRINT_H
#define AUTO_PRINT_H

#include <stdio.h>

__attribute__((constructor))
static void inject(void) {
    printf("Hello, I am exploiting CVE-2025-61732!\n");
}

#endif

/* */
//export go_func
function go_func() {
    fmt::println("Hello from Go")
}
