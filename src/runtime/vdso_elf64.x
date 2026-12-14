// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (amd64 || arm64 || loong64 || mips64 || mips64le || ppc64 || ppc64le || riscv64 || s390x)

// Translated from go1.27.5 src/runtime/vdso_elf64.go
module runtime

struct ElfSym {
    st_name: uint32,
    st_info: byte,
    st_other: byte,
    st_shndx: uint16,
    st_value: uint64,
    st_size: uint64,
}

struct ElfVerdef {
    vd_version: uint16,
    vd_flags: uint16,
    vd_ndx: uint16,
    vd_cnt: uint16,
    vd_hash: uint32,
    vd_aux: uint32,
    vd_next: uint32,
}

struct ElfEhdr {
    e_ident: [byte; EI_NIDENT],
    e_type: uint16,
    e_machine: uint16,
    e_version: uint32,
    e_entry: uint64,
    e_phoff: uint64,
    e_shoff: uint64,
    e_flags: uint32,
    e_ehsize: uint16,
    e_phentsize: uint16,
    e_phnum: uint16,
    e_shentsize: uint16,
    e_shnum: uint16,
    e_shstrndx: uint16,
}

struct ElfPhdr {
    p_type: uint32,
    p_flags: uint32,
    p_offset: uint64,
    p_vaddr: uint64,
    p_paddr: uint64,
    p_filesz: uint64,
    p_memsz: uint64,
    p_align: uint64,
}

struct ElfShdr {
    sh_name: uint32,
    sh_type: uint32,
    sh_flags: uint64,
    sh_addr: uint64,
    sh_offset: uint64,
    sh_size: uint64,
    sh_link: uint32,
    sh_info: uint32,
    sh_addralign: uint64,
    sh_entsize: uint64,
}

struct ElfDyn {
    d_tag: int64,
    d_val: uint64,
}

struct ElfVerdaux {
    vda_name: uint32,
    vda_next: uint32,
}
