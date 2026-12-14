// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (386 || arm)

// Translated from go1.27.5 src/runtime/vdso_elf32.go
module runtime

struct ElfSym {
    st_name: uint32,
    st_value: uint32,
    st_size: uint32,
    st_info: byte,
    st_other: byte,
    st_shndx: uint16,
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
    e_entry: uint32,
    e_phoff: uint32,
    e_shoff: uint32,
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
    p_offset: uint32,
    p_vaddr: uint32,
    p_paddr: uint32,
    p_filesz: uint32,
    p_memsz: uint32,
    p_flags: uint32,
    p_align: uint32,
}

struct ElfShdr {
    sh_name: uint32,
    sh_type: uint32,
    sh_flags: uint32,
    sh_addr: uint32,
    sh_offset: uint32,
    sh_size: uint32,
    sh_link: uint32,
    sh_info: uint32,
    sh_addralign: uint32,
    sh_entsize: uint32,
}

struct ElfDyn {
    d_tag: int32,
    d_val: uint32,
}

struct ElfVerdaux {
    vda_name: uint32,
    vda_next: uint32,
}
