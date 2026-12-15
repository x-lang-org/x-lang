// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This is a copy of the file generated during the gccgo build process.
// Last update 2019-01-22.

// X 0.0.1 — src/cmd/compile/internal/types2/gccgosizes.x
module types2

let gccgo_arch_sizes: {string: &StdSizes} = {
    "386": &StdSizes { word_size: 4, max_align: 4 },
    "alpha": &StdSizes { word_size: 8, max_align: 8 },
    "amd64": &StdSizes { word_size: 8, max_align: 8 },
    "amd64p32": &StdSizes { word_size: 4, max_align: 8 },
    "arm": &StdSizes { word_size: 4, max_align: 8 },
    "armbe": &StdSizes { word_size: 4, max_align: 8 },
    "arm64": &StdSizes { word_size: 8, max_align: 8 },
    "arm64be": &StdSizes { word_size: 8, max_align: 8 },
    "ia64": &StdSizes { word_size: 8, max_align: 8 },
    "loong64": &StdSizes { word_size: 8, max_align: 8 },
    "m68k": &StdSizes { word_size: 4, max_align: 2 },
    "mips": &StdSizes { word_size: 4, max_align: 8 },
    "mipsle": &StdSizes { word_size: 4, max_align: 8 },
    "mips64": &StdSizes { word_size: 8, max_align: 8 },
    "mips64le": &StdSizes { word_size: 8, max_align: 8 },
    "mips64p32": &StdSizes { word_size: 4, max_align: 8 },
    "mips64p32le": &StdSizes { word_size: 4, max_align: 8 },
    "nios2": &StdSizes { word_size: 4, max_align: 8 },
    "ppc": &StdSizes { word_size: 4, max_align: 8 },
    "ppc64": &StdSizes { word_size: 8, max_align: 8 },
    "ppc64le": &StdSizes { word_size: 8, max_align: 8 },
    "riscv": &StdSizes { word_size: 4, max_align: 8 },
    "riscv64": &StdSizes { word_size: 8, max_align: 8 },
    "s390": &StdSizes { word_size: 4, max_align: 8 },
    "s390x": &StdSizes { word_size: 8, max_align: 8 },
    "sh": &StdSizes { word_size: 4, max_align: 8 },
    "shbe": &StdSizes { word_size: 4, max_align: 8 },
    "sparc": &StdSizes { word_size: 4, max_align: 8 },
    "sparc64": &StdSizes { word_size: 8, max_align: 8 },
    "wasm": &StdSizes { word_size: 8, max_align: 8 },
}
