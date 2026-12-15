// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/debug/pe/file_test.x
module pe

import bytes
import debug.dwarf
import internal.testenv
import os
import os.exec
import path.filepath
import reflect
import regexp
import runtime
import strconv
import testing
import text.template

struct FileTest {
    file: string,
    hdr: FileHeader,
    opthdr: any,
    sections: [&SectionHeader],
    symbols: [&Symbol],
    has_no_dwarf_info: boolean,
}

let mutable file_tests: [FileTest] = [FileTest {
    file: "testdata/gcc-386-mingw-obj",
    hdr: FileHeader {
        machine: 0x014c,
        number_of_sections: 0x000c,
        time_date_stamp: 0x0,
        pointer_to_symbol_table: 0x64a,
        number_of_symbols: 0x1e,
        size_of_optional_header: 0x0,
        characteristics: 0x104,
    },
    sections: [&SectionHeader {
        name: ".text",
        virtual_size: 0,
        virtual_address: 0,
        size: 36,
        offset: 500,
        pointer_to_relocations: 1440,
        pointer_to_line_numbers: 0,
        number_of_relocations: 3,
        number_of_line_numbers: 0,
        characteristics: 0x60300020,
    }, &SectionHeader {
        name: ".data",
        virtual_size: 0,
        virtual_address: 0,
        size: 0,
        offset: 0,
        pointer_to_relocations: 0,
        pointer_to_line_numbers: 0,
        number_of_relocations: 0,
        number_of_line_numbers: 0,
        characteristics: 3224371264,
    }, &SectionHeader {
        name: ".bss",
        virtual_size: 0,
        virtual_address: 0,
        size: 0,
        offset: 0,
        pointer_to_relocations: 0,
        pointer_to_line_numbers: 0,
        number_of_relocations: 0,
        number_of_line_numbers: 0,
        characteristics: 3224371328,
    }, &SectionHeader {
        name: ".debug_abbrev",
        virtual_size: 0,
        virtual_address: 0,
        size: 137,
        offset: 536,
        pointer_to_relocations: 0,
        pointer_to_line_numbers: 0,
        number_of_relocations: 0,
        number_of_line_numbers: 0,
        characteristics: 0x42100000,
    }, &SectionHeader {
        name: ".debug_info",
        virtual_size: 0,
        virtual_address: 0,
        size: 418,
        offset: 673,
        pointer_to_relocations: 1470,
        pointer_to_line_numbers: 0,
        number_of_relocations: 7,
        number_of_line_numbers: 0,
        characteristics: 1108344832,
    }, &SectionHeader {
        name: ".debug_line",
        virtual_size: 0,
        virtual_address: 0,
        size: 128,
        offset: 1091,
        pointer_to_relocations: 1540,
        pointer_to_line_numbers: 0,
        number_of_relocations: 1,
        number_of_line_numbers: 0,
        characteristics: 1108344832,
    }, &SectionHeader {
        name: ".rdata",
        virtual_size: 0,
        virtual_address: 0,
        size: 16,
        offset: 1219,
        pointer_to_relocations: 0,
        pointer_to_line_numbers: 0,
        number_of_relocations: 0,
        number_of_line_numbers: 0,
        characteristics: 1076887616,
    }, &SectionHeader {
        name: ".debug_frame",
        virtual_size: 0,
        virtual_address: 0,
        size: 52,
        offset: 1235,
        pointer_to_relocations: 1550,
        pointer_to_line_numbers: 0,
        number_of_relocations: 2,
        number_of_line_numbers: 0,
        characteristics: 1110441984,
    }, &SectionHeader {
        name: ".debug_loc",
        virtual_size: 0,
        virtual_address: 0,
        size: 56,
        offset: 1287,
        pointer_to_relocations: 0,
        pointer_to_line_numbers: 0,
        number_of_relocations: 0,
        number_of_line_numbers: 0,
        characteristics: 1108344832,
    }, &SectionHeader {
        name: ".debug_pubnames",
        virtual_size: 0,
        virtual_address: 0,
        size: 27,
        offset: 1343,
        pointer_to_relocations: 1570,
        pointer_to_line_numbers: 0,
        number_of_relocations: 1,
        number_of_line_numbers: 0,
        characteristics: 1108344832,
    }, &SectionHeader {
        name: ".debug_pubtypes",
        virtual_size: 0,
        virtual_address: 0,
        size: 38,
        offset: 1370,
        pointer_to_relocations: 1580,
        pointer_to_line_numbers: 0,
        number_of_relocations: 1,
        number_of_line_numbers: 0,
        characteristics: 1108344832,
    }, &SectionHeader {
        name: ".debug_aranges",
        virtual_size: 0,
        virtual_address: 0,
        size: 32,
        offset: 1408,
        pointer_to_relocations: 1590,
        pointer_to_line_numbers: 0,
        number_of_relocations: 2,
        number_of_line_numbers: 0,
        characteristics: 1108344832,
    }],
    symbols: [
        &Symbol { name: ".file", value: 0x0, section_number: -2, type: 0x0, storage_class: 0x67 },
        &Symbol { name: "_main", value: 0x0, section_number: 1, type: 0x20, storage_class: 0x2 },
        &Symbol { name: ".text", value: 0x0, section_number: 1, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".data", value: 0x0, section_number: 2, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".bss", value: 0x0, section_number: 3, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".debug_abbrev", value: 0x0, section_number: 4, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".debug_info", value: 0x0, section_number: 5, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".debug_line", value: 0x0, section_number: 6, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".rdata", value: 0x0, section_number: 7, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".debug_frame", value: 0x0, section_number: 8, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".debug_loc", value: 0x0, section_number: 9, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".debug_pubnames", value: 0x0, section_number: 10, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".debug_pubtypes", value: 0x0, section_number: 11, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".debug_aranges", value: 0x0, section_number: 12, type: 0x0, storage_class: 0x3 },
        &Symbol { name: "___main", value: 0x0, section_number: 0, type: 0x20, storage_class: 0x2 },
        &Symbol { name: "_puts", value: 0x0, section_number: 0, type: 0x20, storage_class: 0x2 }
    ],
}, FileTest {
    file: "testdata/gcc-386-mingw-exec",
    hdr: FileHeader {
        machine: 0x014c,
        number_of_sections: 0x000f,
        time_date_stamp: 0x4c6a1b60,
        pointer_to_symbol_table: 0x3c00,
        number_of_symbols: 0x282,
        size_of_optional_header: 0xe0,
        characteristics: 0x107,
    },
    opthdr: &OptionalHeader32 {
        magic: 0x10b,
        major_linker_version: 0x2,
        minor_linker_version: 0x38,
        size_of_code: 0xe00,
        size_of_initialized_data: 0x1a00,
        size_of_uninitialized_data: 0x200,
        address_of_entry_point: 0x1160,
        base_of_code: 0x1000,
        base_of_data: 0x2000,
        image_base: 0x400000,
        section_alignment: 0x1000,
        file_alignment: 0x200,
        major_operating_system_version: 0x4,
        minor_operating_system_version: 0x0,
        major_image_version: 0x1,
        minor_image_version: 0x0,
        major_subsystem_version: 0x4,
        minor_subsystem_version: 0x0,
        win32_version_value: 0x0,
        size_of_image: 0x10000,
        size_of_headers: 0x400,
        check_sum: 0x14abb,
        subsystem: 0x3,
        dll_characteristics: 0x0,
        size_of_stack_reserve: 0x200000,
        size_of_stack_commit: 0x1000,
        size_of_heap_reserve: 0x100000,
        size_of_heap_commit: 0x1000,
        loader_flags: 0x0,
        number_of_rva_and_sizes: 0x10,
        data_directory: ([DataDirectory; 16]) { DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x5000, size: 0x3c8 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x7000, size: 0x18 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 } },
    },
    sections: [&SectionHeader {
        name: ".text",
        virtual_size: 0xcd8,
        virtual_address: 0x1000,
        size: 0xe00,
        offset: 0x400,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x60500060,
    }, &SectionHeader {
        name: ".data",
        virtual_size: 0x10,
        virtual_address: 0x2000,
        size: 0x200,
        offset: 0x1200,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0300040,
    }, &SectionHeader {
        name: ".rdata",
        virtual_size: 0x120,
        virtual_address: 0x3000,
        size: 0x200,
        offset: 0x1400,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x40300040,
    }, &SectionHeader {
        name: ".bss",
        virtual_size: 0xdc,
        virtual_address: 0x4000,
        size: 0x0,
        offset: 0x0,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0400080,
    }, &SectionHeader {
        name: ".idata",
        virtual_size: 0x3c8,
        virtual_address: 0x5000,
        size: 0x400,
        offset: 0x1600,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0300040,
    }, &SectionHeader {
        name: ".CRT",
        virtual_size: 0x18,
        virtual_address: 0x6000,
        size: 0x200,
        offset: 0x1a00,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0300040,
    }, &SectionHeader {
        name: ".tls",
        virtual_size: 0x20,
        virtual_address: 0x7000,
        size: 0x200,
        offset: 0x1c00,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0300040,
    }, &SectionHeader {
        name: ".debug_aranges",
        virtual_size: 0x20,
        virtual_address: 0x8000,
        size: 0x200,
        offset: 0x1e00,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42100000,
    }, &SectionHeader {
        name: ".debug_pubnames",
        virtual_size: 0x51,
        virtual_address: 0x9000,
        size: 0x200,
        offset: 0x2000,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42100000,
    }, &SectionHeader {
        name: ".debug_pubtypes",
        virtual_size: 0x91,
        virtual_address: 0xa000,
        size: 0x200,
        offset: 0x2200,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42100000,
    }, &SectionHeader {
        name: ".debug_info",
        virtual_size: 0xe22,
        virtual_address: 0xb000,
        size: 0x1000,
        offset: 0x2400,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42100000,
    }, &SectionHeader {
        name: ".debug_abbrev",
        virtual_size: 0x157,
        virtual_address: 0xc000,
        size: 0x200,
        offset: 0x3400,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42100000,
    }, &SectionHeader {
        name: ".debug_line",
        virtual_size: 0x144,
        virtual_address: 0xd000,
        size: 0x200,
        offset: 0x3600,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42100000,
    }, &SectionHeader {
        name: ".debug_frame",
        virtual_size: 0x34,
        virtual_address: 0xe000,
        size: 0x200,
        offset: 0x3800,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42300000,
    }, &SectionHeader {
        name: ".debug_loc",
        virtual_size: 0x38,
        virtual_address: 0xf000,
        size: 0x200,
        offset: 0x3a00,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42100000,
    }],
}, FileTest {
    file: "testdata/gcc-386-mingw-no-symbols-exec",
    hdr: FileHeader {
        machine: 0x14c,
        number_of_sections: 0x8,
        time_date_stamp: 0x69676572,
        pointer_to_symbol_table: 0x0,
        number_of_symbols: 0x0,
        size_of_optional_header: 0xe0,
        characteristics: 0x30f,
    },
    opthdr: &OptionalHeader32 {
        magic: 0x10b,
        major_linker_version: 0x2,
        minor_linker_version: 0x18,
        size_of_code: 0xe00,
        size_of_initialized_data: 0x1e00,
        size_of_uninitialized_data: 0x200,
        address_of_entry_point: 0x1280,
        base_of_code: 0x1000,
        base_of_data: 0x2000,
        image_base: 0x400000,
        section_alignment: 0x1000,
        file_alignment: 0x200,
        major_operating_system_version: 0x4,
        minor_operating_system_version: 0x0,
        major_image_version: 0x1,
        minor_image_version: 0x0,
        major_subsystem_version: 0x4,
        minor_subsystem_version: 0x0,
        win32_version_value: 0x0,
        size_of_image: 0x9000,
        size_of_headers: 0x400,
        check_sum: 0x5306,
        subsystem: 0x3,
        dll_characteristics: 0x0,
        size_of_stack_reserve: 0x200000,
        size_of_stack_commit: 0x1000,
        size_of_heap_reserve: 0x100000,
        size_of_heap_commit: 0x1000,
        loader_flags: 0x0,
        number_of_rva_and_sizes: 0x10,
        data_directory: ([DataDirectory; 16]) { DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x6000, size: 0x378 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x8004, size: 0x18 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x60b8, size: 0x7c }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 } },
    },
    sections: [&SectionHeader {
        name: ".text",
        virtual_size: 0xc64,
        virtual_address: 0x1000,
        size: 0xe00,
        offset: 0x400,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x60500060,
    }, &SectionHeader {
        name: ".data",
        virtual_size: 0x10,
        virtual_address: 0x2000,
        size: 0x200,
        offset: 0x1200,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0300040,
    }, &SectionHeader {
        name: ".rdata",
        virtual_size: 0x134,
        virtual_address: 0x3000,
        size: 0x200,
        offset: 0x1400,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x40300040,
    }, &SectionHeader {
        name: ".eh_fram",
        virtual_size: 0x3a0,
        virtual_address: 0x4000,
        size: 0x400,
        offset: 0x1600,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x40300040,
    }, &SectionHeader {
        name: ".bss",
        virtual_size: 0x60,
        virtual_address: 0x5000,
        size: 0x0,
        offset: 0x0,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0300080,
    }, &SectionHeader {
        name: ".idata",
        virtual_size: 0x378,
        virtual_address: 0x6000,
        size: 0x400,
        offset: 0x1a00,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0300040,
    }, &SectionHeader {
        name: ".CRT",
        virtual_size: 0x18,
        virtual_address: 0x7000,
        size: 0x200,
        offset: 0x1e00,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0300040,
    }, &SectionHeader {
        name: ".tls",
        virtual_size: 0x20,
        virtual_address: 0x8000,
        size: 0x200,
        offset: 0x2000,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0300040,
    }],
    has_no_dwarf_info: true,
}, FileTest {
    file: "testdata/gcc-amd64-mingw-obj",
    hdr: FileHeader {
        machine: 0x8664,
        number_of_sections: 0x6,
        time_date_stamp: 0x0,
        pointer_to_symbol_table: 0x198,
        number_of_symbols: 0x12,
        size_of_optional_header: 0x0,
        characteristics: 0x4,
    },
    sections: [&SectionHeader {
        name: ".text",
        virtual_size: 0x0,
        virtual_address: 0x0,
        size: 0x30,
        offset: 0x104,
        pointer_to_relocations: 0x15c,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x3,
        number_of_line_numbers: 0x0,
        characteristics: 0x60500020,
    }, &SectionHeader {
        name: ".data",
        virtual_size: 0x0,
        virtual_address: 0x0,
        size: 0x0,
        offset: 0x0,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0500040,
    }, &SectionHeader {
        name: ".bss",
        virtual_size: 0x0,
        virtual_address: 0x0,
        size: 0x0,
        offset: 0x0,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0500080,
    }, &SectionHeader {
        name: ".rdata",
        virtual_size: 0x0,
        virtual_address: 0x0,
        size: 0x10,
        offset: 0x134,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x40500040,
    }, &SectionHeader {
        name: ".xdata",
        virtual_size: 0x0,
        virtual_address: 0x0,
        size: 0xc,
        offset: 0x144,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x40300040,
    }, &SectionHeader {
        name: ".pdata",
        virtual_size: 0x0,
        virtual_address: 0x0,
        size: 0xc,
        offset: 0x150,
        pointer_to_relocations: 0x17a,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x3,
        number_of_line_numbers: 0x0,
        characteristics: 0x40300040,
    }],
    symbols: [
        &Symbol { name: ".file", value: 0x0, section_number: -2, type: 0x0, storage_class: 0x67 },
        &Symbol { name: "main", value: 0x0, section_number: 1, type: 0x20, storage_class: 0x2 },
        &Symbol { name: ".text", value: 0x0, section_number: 1, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".data", value: 0x0, section_number: 2, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".bss", value: 0x0, section_number: 3, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".rdata", value: 0x0, section_number: 4, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".xdata", value: 0x0, section_number: 5, type: 0x0, storage_class: 0x3 },
        &Symbol { name: ".pdata", value: 0x0, section_number: 6, type: 0x0, storage_class: 0x3 },
        &Symbol { name: "__main", value: 0x0, section_number: 0, type: 0x20, storage_class: 0x2 },
        &Symbol { name: "puts", value: 0x0, section_number: 0, type: 0x20, storage_class: 0x2 }
    ],
    has_no_dwarf_info: true,
}, FileTest {
    file: "testdata/gcc-amd64-mingw-exec",
    hdr: FileHeader {
        machine: 0x8664,
        number_of_sections: 0x11,
        time_date_stamp: 0x53e4364f,
        pointer_to_symbol_table: 0x39600,
        number_of_symbols: 0x6fc,
        size_of_optional_header: 0xf0,
        characteristics: 0x27,
    },
    opthdr: &OptionalHeader64 {
        magic: 0x20b,
        major_linker_version: 0x2,
        minor_linker_version: 0x16,
        size_of_code: 0x6a00,
        size_of_initialized_data: 0x2400,
        size_of_uninitialized_data: 0x1600,
        address_of_entry_point: 0x14e0,
        base_of_code: 0x1000,
        image_base: 0x400000,
        section_alignment: 0x1000,
        file_alignment: 0x200,
        major_operating_system_version: 0x4,
        minor_operating_system_version: 0x0,
        major_image_version: 0x0,
        minor_image_version: 0x0,
        major_subsystem_version: 0x5,
        minor_subsystem_version: 0x2,
        win32_version_value: 0x0,
        size_of_image: 0x45000,
        size_of_headers: 0x600,
        check_sum: 0x46f19,
        subsystem: 0x3,
        dll_characteristics: 0x0,
        size_of_stack_reserve: 0x200000,
        size_of_stack_commit: 0x1000,
        size_of_heap_reserve: 0x100000,
        size_of_heap_commit: 0x1000,
        loader_flags: 0x0,
        number_of_rva_and_sizes: 0x10,
        data_directory: ([DataDirectory; 16]) { DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0xe000, size: 0x990 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0xa000, size: 0x498 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x10000, size: 0x28 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0xe254, size: 0x218 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 } },
    },
    sections: [&SectionHeader {
        name: ".text",
        virtual_size: 0x6860,
        virtual_address: 0x1000,
        size: 0x6a00,
        offset: 0x600,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x60500020,
    }, &SectionHeader {
        name: ".data",
        virtual_size: 0xe0,
        virtual_address: 0x8000,
        size: 0x200,
        offset: 0x7000,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0500040,
    }, &SectionHeader {
        name: ".rdata",
        virtual_size: 0x6b0,
        virtual_address: 0x9000,
        size: 0x800,
        offset: 0x7200,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x40600040,
    }, &SectionHeader {
        name: ".pdata",
        virtual_size: 0x498,
        virtual_address: 0xa000,
        size: 0x600,
        offset: 0x7a00,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x40300040,
    }, &SectionHeader {
        name: ".xdata",
        virtual_size: 0x488,
        virtual_address: 0xb000,
        size: 0x600,
        offset: 0x8000,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x40300040,
    }, &SectionHeader {
        name: ".bss",
        virtual_size: 0x1410,
        virtual_address: 0xc000,
        size: 0x0,
        offset: 0x0,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0600080,
    }, &SectionHeader {
        name: ".idata",
        virtual_size: 0x990,
        virtual_address: 0xe000,
        size: 0xa00,
        offset: 0x8600,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0300040,
    }, &SectionHeader {
        name: ".CRT",
        virtual_size: 0x68,
        virtual_address: 0xf000,
        size: 0x200,
        offset: 0x9000,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0400040,
    }, &SectionHeader {
        name: ".tls",
        virtual_size: 0x48,
        virtual_address: 0x10000,
        size: 0x200,
        offset: 0x9200,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc0600040,
    }, &SectionHeader {
        name: ".debug_aranges",
        virtual_size: 0x600,
        virtual_address: 0x11000,
        size: 0x600,
        offset: 0x9400,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42500040,
    }, &SectionHeader {
        name: ".debug_info",
        virtual_size: 0x1316e,
        virtual_address: 0x12000,
        size: 0x13200,
        offset: 0x9a00,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42100040,
    }, &SectionHeader {
        name: ".debug_abbrev",
        virtual_size: 0x2ccb,
        virtual_address: 0x26000,
        size: 0x2e00,
        offset: 0x1cc00,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42100040,
    }, &SectionHeader {
        name: ".debug_line",
        virtual_size: 0x3c4d,
        virtual_address: 0x29000,
        size: 0x3e00,
        offset: 0x1fa00,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42100040,
    }, &SectionHeader {
        name: ".debug_frame",
        virtual_size: 0x18b8,
        virtual_address: 0x2d000,
        size: 0x1a00,
        offset: 0x23800,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42400040,
    }, &SectionHeader {
        name: ".debug_str",
        virtual_size: 0x396,
        virtual_address: 0x2f000,
        size: 0x400,
        offset: 0x25200,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42100040,
    }, &SectionHeader {
        name: ".debug_loc",
        virtual_size: 0x13240,
        virtual_address: 0x30000,
        size: 0x13400,
        offset: 0x25600,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42100040,
    }, &SectionHeader {
        name: ".debug_ranges",
        virtual_size: 0xa70,
        virtual_address: 0x44000,
        size: 0xc00,
        offset: 0x38a00,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42100040,
    }],
}, FileTest {
    file: "testdata/vmlinuz-4.15.0-47-generic",
    hdr: FileHeader {
        machine: 0x8664,
        number_of_sections: 0x4,
        time_date_stamp: 0x0,
        pointer_to_symbol_table: 0x0,
        number_of_symbols: 0x1,
        size_of_optional_header: 0xa0,
        characteristics: 0x206,
    },
    opthdr: &OptionalHeader64 {
        magic: 0x20b,
        major_linker_version: 0x2,
        minor_linker_version: 0x14,
        size_of_code: 0x7c0590,
        size_of_initialized_data: 0x0,
        size_of_uninitialized_data: 0x168f870,
        address_of_entry_point: 0x4680,
        base_of_code: 0x200,
        image_base: 0x0,
        section_alignment: 0x20,
        file_alignment: 0x20,
        major_operating_system_version: 0x0,
        minor_operating_system_version: 0x0,
        major_image_version: 0x0,
        minor_image_version: 0x0,
        major_subsystem_version: 0x0,
        minor_subsystem_version: 0x0,
        win32_version_value: 0x0,
        size_of_image: 0x1e50000,
        size_of_headers: 0x200,
        check_sum: 0x7c3ab0,
        subsystem: 0xa,
        dll_characteristics: 0x0,
        size_of_stack_reserve: 0x0,
        size_of_stack_commit: 0x0,
        size_of_heap_reserve: 0x0,
        size_of_heap_commit: 0x0,
        loader_flags: 0x0,
        number_of_rva_and_sizes: 0x6,
        data_directory: ([DataDirectory; 16]) { DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x7c07a0, size: 0x778 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 }, DataDirectory { virtual_address: 0x0, size: 0x0 } },
    },
    sections: [&SectionHeader {
        name: ".setup",
        virtual_size: 0x41e0,
        virtual_address: 0x200,
        size: 0x41e0,
        offset: 0x200,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x60500020,
    }, &SectionHeader {
        name: ".reloc",
        virtual_size: 0x20,
        virtual_address: 0x43e0,
        size: 0x20,
        offset: 0x43e0,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x42100040,
    }, &SectionHeader {
        name: ".text",
        virtual_size: 0x7bc390,
        virtual_address: 0x4400,
        size: 0x7bc390,
        offset: 0x4400,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0x60500020,
    }, &SectionHeader {
        name: ".bss",
        virtual_size: 0x168f870,
        virtual_address: 0x7c0790,
        size: 0x0,
        offset: 0x0,
        pointer_to_relocations: 0x0,
        pointer_to_line_numbers: 0x0,
        number_of_relocations: 0x0,
        number_of_line_numbers: 0x0,
        characteristics: 0xc8000080,
    }],
    has_no_dwarf_info: true,
}]

function is_opt_hdr_eq(a: any, b: any) -> boolean {
    when a is {
        &OptionalHeader32 as va => {
            let (vb, ok) = try_as<&OptionalHeader32>(b)
            if not ok {
                return false
            }
            return *vb == *va
        }
        &OptionalHeader64 as va => {
            let (vb, ok) = try_as<&OptionalHeader64>(b)
            if not ok {
                return false
            }
            return *vb == *va
        }
        nil => {
            return b == nil
        }
    }
    return false
}

export function test_open(mutable t: &testing::T) {
    for i in 0..<file_tests.length() {
        let tt = &file_tests[i]
        let (mutable f, mutable err) = open(tt.file)
        if err != nil {
            t.error(err)
            continue
        }
        if not reflect::deep_equal(f.file_header, tt.hdr) {
            t.errorf("open %s:\n\thave %#v\n\twant %#v\n", tt.file, f.file_header, tt.hdr)
            continue
        }
        if not is_opt_hdr_eq(tt.opthdr, f.optional_header) {
            t.errorf("open %s:\n\thave %#v\n\twant %#v\n", tt.file, f.optional_header, tt.opthdr)
            continue
        }
        for (i, sh) in f.sections {
            if i >= tt.sections.length() {
                break
            }
            let have = &sh.section_header
            let want = tt.sections[i]
            if not reflect::deep_equal(have, want) {
                t.errorf("open %s, section %d:\n\thave %#v\n\twant %#v\n", tt.file, i, have, want)
            }
        }
        let tn = tt.sections.length()
        let fn = f.sections.length()
        if tn != fn {
            t.errorf("open %s: len(Sections) = %d, want %d", tt.file, fn, tn)
        }
        for (i, have) in f.symbols {
            if i >= tt.symbols.length() {
                break
            }
            let want = tt.symbols[i]
            if not reflect::deep_equal(have, want) {
                t.errorf("open %s, symbol %d:\n\thave %#v\n\twant %#v\n", tt.file, i, have, want)
            }
        }
        if not tt.has_no_dwarf_info {
            (_, err) = f.dwarf()
            if err != nil {
                t.errorf("fetching %s dwarf details failed: %v", tt.file, err)
            }
        }
    }
}

export function test_open_failure(mutable t: &testing::T) {
    let filename = "file.go"
    let (_, err) = open(filename)
    if err == nil {
        t.errorf("open %s: succeeded unexpectedly", filename)
    }
}

const LINK_NO_CGO = 0

const LINK_CGO_DEFAULT = 1

const LINK_CGO_INTERNAL = 2

const LINK_CGO_EXTERNAL = 3

function get_image_base(f: &File) -> uintptr {
    when f.optional_header is {
        &OptionalHeader32 as oh => {
            return oh.image_base as uintptr
        }
        &OptionalHeader64 as oh => {
            return oh.image_base as uintptr
        }
        _ => {
            panic("unexpected optionalheader type")
        }
    }
}

function test_dwarf_inner(mutable t: &testing::T, linktype: integer) {
    if runtime::GOOS != "windows" {
        t.skip("skipping windows only test")
    }
    testenv::must_have_go_run(t)
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "a.x")
    let (mutable file, mutable err) = os::create(src)
    if err != nil {
        t.fatal(err)
    }
    err = template::must(template::new("main").parse(TESTPROG)).execute(file, linktype != LINK_NO_CGO)
    if err != nil {
        {
            let err = file.close()
            if err != nil {
                t.error(err)
            }
        }
        t.fatal(err)
    }
    {
        let err = file.close()
        if err != nil {
            t.fatal(err)
        }
    }
    let exe = filepath::join(tmpdir, "a.exe")
    let mutable args = ["build", "-o", exe]
    when linktype is {
        LINK_NO_CGO => {
        }
        LINK_CGO_DEFAULT => {
        }
        LINK_CGO_INTERNAL => {
            args = args.appending_all(["-ldflags", "-linkmode=internal"])
        }
        LINK_CGO_EXTERNAL => {
            args = args.appending_all(["-ldflags", "-linkmode=external"])
        }
        _ => {
            t.fatalf("invalid linktype parameter of %v", linktype)
        }
    }
    args = args.appending(src)
    let (mutable out, _re_0_1) = exec::command(testenv::go_tool_path(t), args...).combined_output()
    err = _re_0_1
    if err != nil {
        t.fatalf("building test executable for linktype %d failed: %s %s", linktype, err, out)
    }
    (out, err) = exec::command(exe).combined_output()
    if err != nil {
        t.fatalf("running test executable failed: %s %s", err, out)
    }
    t.logf("Testprog output:\n%s", out as string)
    let matches = regexp::must_compile("offset=(.*)\n").find_string_submatch(out as string)
    if matches.length() < 2 {
        t.fatalf("unexpected program output: %s", out)
    }
    let (wantoffset, _re_1_1) = strconv::parse_uint(matches[1], 0, 64)
    err = _re_1_1
    if err != nil {
        t.fatalf("unexpected main offset %q: %s", matches[1], err)
    }
    let (mutable f, _re_2_1) = open(exe)
    err = _re_2_1
    if err != nil {
        t.fatal(err)
    }
    defer f.close()
    let image_base = get_image_base(f)
    let mutable found_debug_gdb_scripts_section: boolean = false
    for sect in f.sections {
        if sect.section_header.name == ".debug_gdb_scripts" or sect.section_header.name == ".zdebug_gdb_scripts" {
            found_debug_gdb_scripts_section = true
        }
    }
    if not found_debug_gdb_scripts_section {
        t.error(".debug_gdb_scripts section is not found")
    }
    let (mutable d, _re_3_1) = f.dwarf()
    err = _re_3_1
    if err != nil {
        t.fatal(err)
    }
    let mutable r = d.reader()
    loop {
        let (mutable e, err) = r.next()
        if err != nil {
            t.fatal("r.Next:", err)
        }
        if e == nil {
            break
        }
        if e.tag == dwarf::TAG_SUBPROGRAM {
            let (name, ok) = try_as<string>(e.val(dwarf::ATTR_NAME))
            if ok and name == "main.main" {
                t.logf("Found main.main")
                let (addr, ok) = try_as<uint64>(e.val(dwarf::ATTR_LOWPC))
                if not ok {
                    t.fatal("Failed to get AttrLowpc")
                }
                let offset = (addr as uintptr) - image_base
                if offset != wantoffset as uintptr {
                    t.fatalf("Runtime offset (0x%x) did " + "not match dwarf offset " + "(0x%x)", wantoffset, offset)
                }
                return
            }
        }
    }
    t.fatal("main.main not found")
}

export function test_bss_has_zeros(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    if runtime::GOOS != "windows" {
        t.skip("skipping windows only test")
    }
    let (gccpath, mutable err) = exec::look_path("gcc")
    if err != nil {
        t.skip("skipping test: gcc is missing")
    }
    let tmpdir = t.temp_dir()
    let srcpath = filepath::join(tmpdir, "a.c")
    let src = "\n#include <stdio.h>\n\nint zero = 0;\n\nint\nmain(void)\n{\n\tprintf(\"%d\\n\", zero);\n\treturn 0;\n}\n"
    err = os::write_file(srcpath, src as [byte], 0o644)
    if err != nil {
        t.fatal(err)
    }
    let objpath = filepath::join(tmpdir, "a.obj")
    let mutable cmd = exec::command(gccpath, "-c", srcpath, "-o", objpath)
    let (out, _re_4_1) = cmd.combined_output()
    err = _re_4_1
    if err != nil {
        t.fatalf("failed to build object file: %v - %v", err, out as string)
    }
    let (mutable f, _re_5_1) = open(objpath)
    err = _re_5_1
    if err != nil {
        t.fatal(err)
    }
    defer f.close()
    let mutable bss: &Section = nil
    for sect in f.sections {
        if sect.section_header.name == ".bss" {
            bss = sect
            break
        }
    }
    if bss == nil {
        t.fatal("could not find .bss section")
    }
    {
        let (_, err) = bss.data()
        if err == nil {
            t.error("bss.Data succeeded, expected error")
        }
    }
}

export function test_dwarf(t: &testing::T) {
    test_dwarf_inner(t, LINK_NO_CGO)
}

const TESTPROG = "module main\n\nimport fmt\nimport syscall\nimport unsafe\n\nstruct module_info {\n    base_of_dll: uintptr,\n    size_of_image: uint32,\n    entry_point: uintptr,\n}\n\nfunction add(p: unsafe::Pointer, x: uintptr) -> unsafe::Pointer {\n    return unsafe::Pointer((p as uintptr) + x)\n}\n\nfunction func_pc(f: any) -> uintptr {\n    let mutable a: uintptr\n    return **((add((&f) as unsafe::Pointer, unsafe::sizeof(a))) as &&uintptr)\n}\n\nfunction main() {\n    let kernel32 = syscall::must_load_dll(\"kernel32.dll\")\n    let psapi = syscall::must_load_dll(\"psapi.dll\")\n    let get_module_handle = kernel32.must_find_proc(\"GetModuleHandleW\")\n    let get_current_process = kernel32.must_find_proc(\"GetCurrentProcess\")\n    let get_module_information = psapi.must_find_proc(\"GetModuleInformation\")\n\n    let (mutable proc_handle, _, _) = get_current_process.call()\n    let (mutable module_handle, _, mutable err) = get_module_handle.call(0)\n    if module_handle == 0 {\n        panic(fmt::sprintf(\"GetModuleHandle() failed: %d\", err))\n    }\n\n    let mutable info: module_info\n    let (mutable ret, _, err) = get_module_information.call(proc_handle, module_handle, uintptr((&info) as unsafe::Pointer), unsafe::sizeof(info))\n\n    if ret == 0 {\n        panic(fmt::sprintf(\"GetModuleInformation() failed: %d\", err))\n    }\n\n    let offset = func_pc(main) - info.base_of_dll\n    fmt::printf(\"base=0x%x\\n\", info.base_of_dll)\n    fmt::printf(\"main=%p\\n\", main)\n    fmt::printf(\"offset=0x%x\\n\", offset)\n}\n"

export function test_building_windows_gui(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::GOOS != "windows" {
        t.skip("skipping windows only test")
    }
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "a.x")
    {
        let err = os::write_file(src, "module main\n\nfunction main() {}\n" as [byte], 0o644)
        if err != nil {
            t.fatal(err)
        }
    }
    let exe = filepath::join(tmpdir, "a.exe")
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-ldflags", "-H=windowsgui", "-o", exe, src)
    let (out, mutable err) = cmd.combined_output()
    if err != nil {
        t.fatalf("building test executable failed: %s %s", err, out)
    }
    let (mutable f, _re_6_1) = open(exe)
    err = _re_6_1
    if err != nil {
        t.fatal(err)
    }
    defer f.close()
    {
        let oh = f.optional_header
        when oh is {
            &OptionalHeader32 as oh => {
                if oh.subsystem != IMAGE_SUBSYSTEM_WINDOWS_GUI {
                    t.errorf("unexpected Subsystem value: have %d, but want %d", oh.subsystem, IMAGE_SUBSYSTEM_WINDOWS_GUI)
                }
            }
            &OptionalHeader64 as oh => {
                if oh.subsystem != IMAGE_SUBSYSTEM_WINDOWS_GUI {
                    t.errorf("unexpected Subsystem value: have %d, but want %d", oh.subsystem, IMAGE_SUBSYSTEM_WINDOWS_GUI)
                }
            }
            _ => {
                t.fatalf("unexpected OptionalHeader type: have %T, but want *pe.OptionalHeader32 or *pe.OptionalHeader64", oh)
            }
        }
    }
}

export function test_import_table_in_unknown_section(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        t.skip("skipping Windows-only test")
    }
    // ws2_32.dll import table is located in ".rdata" section,
    // so it is good enough to test issue #16103.
    const FILENAME = "ws2_32.dll"
    let (path, mutable err) = exec::look_path(FILENAME)
    if err != nil {
        t.fatalf("unable to locate required file %q in search path: %s", FILENAME, err)
    }
    let (mutable f, _re_7_1) = open(path)
    err = _re_7_1
    if err != nil {
        t.error(err)
    }
    defer f.close()
    let (symbols, _re_8_1) = f.imported_symbols()
    err = _re_8_1
    if err != nil {
        t.error(err)
    }
    if symbols.length() == 0 {
        t.fatalf("unable to locate any imported symbols within file %q.", path)
    }
}

export function test_invalid_optional_header_magic(mutable t: &testing::T) {
    let data = ("\x00\x00\x00\x0000000\x00\x00\x00\x00\x00\x00\x000000" + "00000000000000000000" + "000000000\x00\x00\x0000000000" + "00000000000000000000" + "0000000000000000") as [byte]
    let (_, err) = new_file(bytes::new_reader(data))
    if err == nil {
        t.fatal("NewFile succeeded unexpectedly")
    }
}

export function test_imported_symbols_no_panic_missing_optional_header(mutable t: &testing::T) {
    let (data, mutable err) = os::read_file("testdata/gcc-amd64-mingw-obj")
    if err != nil {
        t.fatal(err)
    }
    let (mutable f, _re_9_1) = new_file(bytes::new_reader(data))
    err = _re_9_1
    if err != nil {
        t.fatal(err)
    }
    if f.optional_header != nil {
        t.fatal("expected f.OptionalHeader to be nil, received non-nil optional header")
    }
    let (syms, _re_10_1) = f.imported_symbols()
    err = _re_10_1
    if err != nil {
        t.fatal(err)
    }
    if syms.length() != 0 {
        t.fatalf("expected len(syms) == 0, received len(syms) = %d", syms.length())
    }
}

export function test_imported_symbols_no_panic_with_slice_out_of_bound(mutable t: &testing::T) {
    let data = ("L\x01\b\x00regi\x00\x00\x00\x00\x00\x00\x00\x00\xe0\x00\x0f\x03" + "\v\x01\x02\x18\x00\x0e\x00\x00\x00\x1e\x00\x00\x00\x02\x00\x00\x80\x12\x00\x00" + "\x00\x10\x00\x00\x00 \x00\x00\x00\x00@\x00\x00\x10\x00\x00\x00\x02\x00\x00" + "\x04\x00\x00\x00\x01\x00\x00\x00\x04\x00\x00\x00\x00\x00\x00\x00\x00\x90\x00\x00" + "\x00\x04\x00\x00\x06S\x00\x00\x03\x00\x00\x00\x00\x00 \x00\x00\x10\x00\x00" + "\x00\x00\x10\x00\x00\x10\x00\x00\x00\x00\x00\x00\x10\x00\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00`\x00\x00x\x03\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x04\x80\x00\x00\x18\x00\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xb8`\x00\x00|\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00.text\x00\x00\x00d\f\x00\x00\x00\x10\x00\x00" + "\x00\x0e\x00\x00\x00\x04\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "`\x00P`.data\x00\x00\x00\x10\x00\x00\x00\x00 \x00\x00" + "\x00\x02\x00\x00\x00\x12\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "@\x000\xc0.rdata\x00\x004\x01\x00\x00\x000\x00\x00" + "\x00\x02\x00\x00\x00\x14\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "@\x000@.eh_fram\xa0\x03\x00\x00\x00@\x00\x00" + "\x00\x04\x00\x00\x00\x16\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "@\x000@.bss\x00\x00\x00\x00`\x00\x00\x00\x00P\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\x80\x000\xc0.idata\x00\x00x\x03\x00\x00\x00`\x00\x00" + "\x04\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00@\x00" + "0\xc0.CRT\x00\x00\x00\x00\x18\x00\x00\x00\x00p\x00\x00\x00\x02" + "\x00\x00\x00\x1e\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00@\x00" + "0\xc0.tls\x00\x00\x00\x00 \x00\x00\x00\x00\x80\x00\x00\x00\x02" + "\x00\x00\x00 \x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x001\xc9" + "H\x895\x1d") as [byte]
    let (mutable f, mutable err) = new_file(bytes::new_reader(data))
    if err != nil {
        t.fatal(err)
    }
    let (syms, _re_11_1) = f.imported_symbols()
    err = _re_11_1
    if err != nil {
        t.fatal(err)
    }
    if syms.length() != 0 {
        t.fatalf("expected len(syms) == 0, received len(syms) = %d", syms.length())
    }
}
