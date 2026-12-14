// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/pe/file_test.go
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
    sections: [
        &SectionHeader { ".text", 0, 0, 36, 500, 1440, 0, 3, 0, 0x60300020 },
        &SectionHeader { ".data", 0, 0, 0, 0, 0, 0, 0, 0, 3224371264 },
        &SectionHeader { ".bss", 0, 0, 0, 0, 0, 0, 0, 0, 3224371328 },
        &SectionHeader { ".debug_abbrev", 0, 0, 137, 536, 0, 0, 0, 0, 0x42100000 },
        &SectionHeader { ".debug_info", 0, 0, 418, 673, 1470, 0, 7, 0, 1108344832 },
        &SectionHeader { ".debug_line", 0, 0, 128, 1091, 1540, 0, 1, 0, 1108344832 },
        &SectionHeader { ".rdata", 0, 0, 16, 1219, 0, 0, 0, 0, 1076887616 },
        &SectionHeader { ".debug_frame", 0, 0, 52, 1235, 1550, 0, 2, 0, 1110441984 },
        &SectionHeader { ".debug_loc", 0, 0, 56, 1287, 0, 0, 0, 0, 1108344832 },
        &SectionHeader { ".debug_pubnames", 0, 0, 27, 1343, 1570, 0, 1, 0, 1108344832 },
        &SectionHeader { ".debug_pubtypes", 0, 0, 38, 1370, 1580, 0, 1, 0, 1108344832 },
        &SectionHeader { ".debug_aranges", 0, 0, 32, 1408, 1590, 0, 2, 0, 1108344832 }
    ],
    symbols: [
        &Symbol { ".file", 0x0, -2, 0x0, 0x67 }, &Symbol { "_main", 0x0, 1, 0x20, 0x2 },
        &Symbol { ".text", 0x0, 1, 0x0, 0x3 }, &Symbol { ".data", 0x0, 2, 0x0, 0x3 },
        &Symbol { ".bss", 0x0, 3, 0x0, 0x3 }, &Symbol { ".debug_abbrev", 0x0, 4, 0x0, 0x3 },
        &Symbol { ".debug_info", 0x0, 5, 0x0, 0x3 }, &Symbol { ".debug_line", 0x0, 6, 0x0, 0x3 },
        &Symbol { ".rdata", 0x0, 7, 0x0, 0x3 }, &Symbol { ".debug_frame", 0x0, 8, 0x0, 0x3 },
        &Symbol { ".debug_loc", 0x0, 9, 0x0, 0x3 },
        &Symbol { ".debug_pubnames", 0x0, 10, 0x0, 0x3 },
        &Symbol { ".debug_pubtypes", 0x0, 11, 0x0, 0x3 },
        &Symbol { ".debug_aranges", 0x0, 12, 0x0, 0x3 }, &Symbol { "___main", 0x0, 0, 0x20, 0x2 },
        &Symbol { "_puts", 0x0, 0, 0x20, 0x2 }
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
        data_directory: [
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x5000, size: 0x3c8 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x7000, size: 0x18 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 }
        ],
    },
    sections: [
        &SectionHeader { ".text", 0xcd8, 0x1000, 0xe00, 0x400, 0x0, 0x0, 0x0, 0x0, 0x60500060 },
        &SectionHeader { ".data", 0x10, 0x2000, 0x200, 0x1200, 0x0, 0x0, 0x0, 0x0, 0xc0300040 },
        &SectionHeader { ".rdata", 0x120, 0x3000, 0x200, 0x1400, 0x0, 0x0, 0x0, 0x0, 0x40300040 },
        &SectionHeader { ".bss", 0xdc, 0x4000, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0xc0400080 },
        &SectionHeader { ".idata", 0x3c8, 0x5000, 0x400, 0x1600, 0x0, 0x0, 0x0, 0x0, 0xc0300040 },
        &SectionHeader { ".CRT", 0x18, 0x6000, 0x200, 0x1a00, 0x0, 0x0, 0x0, 0x0, 0xc0300040 },
        &SectionHeader { ".tls", 0x20, 0x7000, 0x200, 0x1c00, 0x0, 0x0, 0x0, 0x0, 0xc0300040 },
        &SectionHeader { ".debug_aranges", 0x20, 0x8000, 0x200, 0x1e00, 0x0, 0x0, 0x0, 0x0, 0x42100000 },
        &SectionHeader { ".debug_pubnames", 0x51, 0x9000, 0x200, 0x2000, 0x0, 0x0, 0x0, 0x0, 0x42100000 },
        &SectionHeader { ".debug_pubtypes", 0x91, 0xa000, 0x200, 0x2200, 0x0, 0x0, 0x0, 0x0, 0x42100000 },
        &SectionHeader { ".debug_info", 0xe22, 0xb000, 0x1000, 0x2400, 0x0, 0x0, 0x0, 0x0, 0x42100000 },
        &SectionHeader { ".debug_abbrev", 0x157, 0xc000, 0x200, 0x3400, 0x0, 0x0, 0x0, 0x0, 0x42100000 },
        &SectionHeader { ".debug_line", 0x144, 0xd000, 0x200, 0x3600, 0x0, 0x0, 0x0, 0x0, 0x42100000 },
        &SectionHeader { ".debug_frame", 0x34, 0xe000, 0x200, 0x3800, 0x0, 0x0, 0x0, 0x0, 0x42300000 },
        &SectionHeader { ".debug_loc", 0x38, 0xf000, 0x200, 0x3a00, 0x0, 0x0, 0x0, 0x0, 0x42100000 }
    ],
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
        data_directory: [
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x6000, size: 0x378 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x8004, size: 0x18 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x60b8, size: 0x7c },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 }
        ],
    },
    sections: [
        &SectionHeader { ".text", 0xc64, 0x1000, 0xe00, 0x400, 0x0, 0x0, 0x0, 0x0, 0x60500060 },
        &SectionHeader { ".data", 0x10, 0x2000, 0x200, 0x1200, 0x0, 0x0, 0x0, 0x0, 0xc0300040 },
        &SectionHeader { ".rdata", 0x134, 0x3000, 0x200, 0x1400, 0x0, 0x0, 0x0, 0x0, 0x40300040 },
        &SectionHeader { ".eh_fram", 0x3a0, 0x4000, 0x400, 0x1600, 0x0, 0x0, 0x0, 0x0, 0x40300040 },
        &SectionHeader { ".bss", 0x60, 0x5000, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0xc0300080 },
        &SectionHeader { ".idata", 0x378, 0x6000, 0x400, 0x1a00, 0x0, 0x0, 0x0, 0x0, 0xc0300040 },
        &SectionHeader { ".CRT", 0x18, 0x7000, 0x200, 0x1e00, 0x0, 0x0, 0x0, 0x0, 0xc0300040 },
        &SectionHeader { ".tls", 0x20, 0x8000, 0x200, 0x2000, 0x0, 0x0, 0x0, 0x0, 0xc0300040 }
    ],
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
    sections: [
        &SectionHeader { ".text", 0x0, 0x0, 0x30, 0x104, 0x15c, 0x0, 0x3, 0x0, 0x60500020 },
        &SectionHeader { ".data", 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0xc0500040 },
        &SectionHeader { ".bss", 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0xc0500080 },
        &SectionHeader { ".rdata", 0x0, 0x0, 0x10, 0x134, 0x0, 0x0, 0x0, 0x0, 0x40500040 },
        &SectionHeader { ".xdata", 0x0, 0x0, 0xc, 0x144, 0x0, 0x0, 0x0, 0x0, 0x40300040 },
        &SectionHeader { ".pdata", 0x0, 0x0, 0xc, 0x150, 0x17a, 0x0, 0x3, 0x0, 0x40300040 }
    ],
    symbols: [
        &Symbol { ".file", 0x0, -2, 0x0, 0x67 }, &Symbol { "main", 0x0, 1, 0x20, 0x2 },
        &Symbol { ".text", 0x0, 1, 0x0, 0x3 }, &Symbol { ".data", 0x0, 2, 0x0, 0x3 },
        &Symbol { ".bss", 0x0, 3, 0x0, 0x3 }, &Symbol { ".rdata", 0x0, 4, 0x0, 0x3 },
        &Symbol { ".xdata", 0x0, 5, 0x0, 0x3 }, &Symbol { ".pdata", 0x0, 6, 0x0, 0x3 },
        &Symbol { "__main", 0x0, 0, 0x20, 0x2 }, &Symbol { "puts", 0x0, 0, 0x20, 0x2 }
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
        data_directory: [
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0xe000, size: 0x990 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0xa000, size: 0x498 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x10000, size: 0x28 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0xe254, size: 0x218 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 }
        ],
    },
    sections: [
        &SectionHeader { ".text", 0x6860, 0x1000, 0x6a00, 0x600, 0x0, 0x0, 0x0, 0x0, 0x60500020 },
        &SectionHeader { ".data", 0xe0, 0x8000, 0x200, 0x7000, 0x0, 0x0, 0x0, 0x0, 0xc0500040 },
        &SectionHeader { ".rdata", 0x6b0, 0x9000, 0x800, 0x7200, 0x0, 0x0, 0x0, 0x0, 0x40600040 },
        &SectionHeader { ".pdata", 0x498, 0xa000, 0x600, 0x7a00, 0x0, 0x0, 0x0, 0x0, 0x40300040 },
        &SectionHeader { ".xdata", 0x488, 0xb000, 0x600, 0x8000, 0x0, 0x0, 0x0, 0x0, 0x40300040 },
        &SectionHeader { ".bss", 0x1410, 0xc000, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0xc0600080 },
        &SectionHeader { ".idata", 0x990, 0xe000, 0xa00, 0x8600, 0x0, 0x0, 0x0, 0x0, 0xc0300040 },
        &SectionHeader { ".CRT", 0x68, 0xf000, 0x200, 0x9000, 0x0, 0x0, 0x0, 0x0, 0xc0400040 },
        &SectionHeader { ".tls", 0x48, 0x10000, 0x200, 0x9200, 0x0, 0x0, 0x0, 0x0, 0xc0600040 },
        &SectionHeader { ".debug_aranges", 0x600, 0x11000, 0x600, 0x9400, 0x0, 0x0, 0x0, 0x0, 0x42500040 },
        &SectionHeader { ".debug_info", 0x1316e, 0x12000, 0x13200, 0x9a00, 0x0, 0x0, 0x0, 0x0, 0x42100040 },
        &SectionHeader { ".debug_abbrev", 0x2ccb, 0x26000, 0x2e00, 0x1cc00, 0x0, 0x0, 0x0, 0x0, 0x42100040 },
        &SectionHeader { ".debug_line", 0x3c4d, 0x29000, 0x3e00, 0x1fa00, 0x0, 0x0, 0x0, 0x0, 0x42100040 },
        &SectionHeader { ".debug_frame", 0x18b8, 0x2d000, 0x1a00, 0x23800, 0x0, 0x0, 0x0, 0x0, 0x42400040 },
        &SectionHeader { ".debug_str", 0x396, 0x2f000, 0x400, 0x25200, 0x0, 0x0, 0x0, 0x0, 0x42100040 },
        &SectionHeader { ".debug_loc", 0x13240, 0x30000, 0x13400, 0x25600, 0x0, 0x0, 0x0, 0x0, 0x42100040 },
        &SectionHeader { ".debug_ranges", 0xa70, 0x44000, 0xc00, 0x38a00, 0x0, 0x0, 0x0, 0x0, 0x42100040 }
    ],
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
        data_directory: [
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x7c07a0, size: 0x778 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 },
            DataDirectory { virtual_address: 0x0, size: 0x0 }
        ],
    },
    sections: [&SectionHeader { ".setup", 0x41e0, 0x200, 0x41e0, 0x200, 0x0, 0x0, 0x0, 0x0, 0x60500020 }, &SectionHeader { ".reloc", 0x20, 0x43e0, 0x20, 0x43e0, 0x0, 0x0, 0x0, 0x0, 0x42100040 }, &SectionHeader { ".text", 0x7bc390, 0x4400, 0x7bc390, 0x4400, 0x0, 0x0, 0x0, 0x0, 0x60500020 }, &SectionHeader { ".bss", 0x168f870, 0x7c0790, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0xc8000080 }],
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
            t.common.error(err)
            continue
        }
        if not reflect::deep_equal(f.file_header, tt.hdr) {
            t.common.errorf("open %s:\n\thave %#v\n\twant %#v\n", tt.file, f.file_header, tt.hdr)
            continue
        }
        if not is_opt_hdr_eq(tt.opthdr, f.optional_header) {
            t.common.errorf("open %s:\n\thave %#v\n\twant %#v\n", tt.file, f.optional_header, tt.opthdr)
            continue
        }
        for (i, sh) in f.sections {
            if i >= tt.sections.length() {
                break
            }
            let have = &sh.section_header
            let want = tt.sections[i]
            if not reflect::deep_equal(have, want) {
                t.common.errorf("open %s, section %d:\n\thave %#v\n\twant %#v\n", tt.file, i, have, want)
            }
        }
        let tn = tt.sections.length()
        let fn = f.sections.length()
        if tn != fn {
            t.common.errorf("open %s: len(Sections) = %d, want %d", tt.file, fn, tn)
        }
        for (i, have) in f.symbols {
            if i >= tt.symbols.length() {
                break
            }
            let want = tt.symbols[i]
            if not reflect::deep_equal(have, want) {
                t.common.errorf("open %s, symbol %d:\n\thave %#v\n\twant %#v\n", tt.file, i, have, want)
            }
        }
        if not tt.has_no_dwarf_info {
            (_, err) = f.dwarf()
            if err != nil {
                t.common.errorf("fetching %s dwarf details failed: %v", tt.file, err)
            }
        }
    }
}

export function test_open_failure(mutable t: &testing::T) {
    let filename = "file.go"
    let (_, err) = open(filename)
    if err == nil {
        t.common.errorf("open %s: succeeded unexpectedly", filename)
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
        t.common.skip("skipping windows only test")
    }
    testenv::must_have_go_run(t)
    let tmpdir = t.common.temp_dir()
    let src = filepath::join(tmpdir, "a.go")
    let (mutable file, mutable err) = os::create(src)
    if err != nil {
        t.common.fatal(err)
    }
    err = template::must(template::new("main").parse(TESTPROG)).execute(file, linktype != LINK_NO_CGO)
    if err != nil {
        {
            let err = file.close()
            if err != nil {
                t.common.error(err)
            }
        }
        t.common.fatal(err)
    }
    {
        let err = file.close()
        if err != nil {
            t.common.fatal(err)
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
            t.common.fatalf("invalid linktype parameter of %v", linktype)
        }
    }
    args = args.appending(src)
    let mutable out: [byte] = nil
    (out, err) = exec::command(testenv::go_tool_path(t), args...).combined_output()
    if err != nil {
        t.common.fatalf("building test executable for linktype %d failed: %s %s", linktype, err, out)
    }
    (out, err) = exec::command(exe).combined_output()
    if err != nil {
        t.common.fatalf("running test executable failed: %s %s", err, out)
    }
    t.common.logf("Testprog output:\n%s", out as string)
    let matches = regexp::must_compile("offset=(.*)\n").find_string_submatch(out as string)
    if matches.length() < 2 {
        t.common.fatalf("unexpected program output: %s", out)
    }
    let mutable wantoffset: uint64 = 0
    (wantoffset, err) = strconv::parse_uint(matches[1], 0, 64)
    if err != nil {
        t.common.fatalf("unexpected main offset %q: %s", matches[1], err)
    }
    let mutable f: &File = nil
    (f, err) = open(exe)
    if err != nil {
        t.common.fatal(err)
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
        t.common.error(".debug_gdb_scripts section is not found")
    }
    let mutable d: &dwarf::Data = nil
    (d, err) = f.dwarf()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable r = d.reader()
    loop {
        let (mutable e, err) = r.next()
        if err != nil {
            t.common.fatal("r.Next:", err)
        }
        if e == nil {
            break
        }
        if e.tag == dwarf::TAG_SUBPROGRAM {
            let (name, ok) = try_as<string>(e.val(dwarf::ATTR_NAME))
            if ok and name == "main.main" {
                t.common.logf("Found main.main")
                let (addr, ok) = try_as<uint64>(e.val(dwarf::ATTR_LOWPC))
                if not ok {
                    t.common.fatal("Failed to get AttrLowpc")
                }
                let offset = (addr as uintptr) - image_base
                if offset != wantoffset as uintptr {
                    t.common.fatalf("Runtime offset (0x%x) did " + "not match dwarf offset " + "(0x%x)", wantoffset, offset)
                }
                return
            }
        }
    }
    t.common.fatal("main.main not found")
}

export function test_bss_has_zeros(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    if runtime::GOOS != "windows" {
        t.common.skip("skipping windows only test")
    }
    let (gccpath, mutable err) = exec::look_path("gcc")
    if err != nil {
        t.common.skip("skipping test: gcc is missing")
    }
    let tmpdir = t.common.temp_dir()
    let srcpath = filepath::join(tmpdir, "a.c")
    let src = "\n#include <stdio.h>\n\nint zero = 0;\n\nint\nmain(void)\n{\n\tprintf(\"%d\\n\", zero);\n\treturn 0;\n}\n"
    err = os::write_file(srcpath, src as [byte], 0o644)
    if err != nil {
        t.common.fatal(err)
    }
    let objpath = filepath::join(tmpdir, "a.obj")
    let mutable cmd = exec::command(gccpath, "-c", srcpath, "-o", objpath)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("failed to build object file: %v - %v", err, out as string)
    }
    let mutable f: &File = nil
    (f, err) = open(objpath)
    if err != nil {
        t.common.fatal(err)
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
        t.common.fatal("could not find .bss section")
    }
    {
        let (_, err) = bss.data()
        if err == nil {
            t.common.error("bss.Data succeeded, expected error")
        }
    }
}

export function test_dwarf(t: &testing::T) {
    test_dwarf_inner(t, LINK_NO_CGO)
}

const TESTPROG = "\npackage main\n\nimport \"fmt\"\nimport \"syscall\"\nimport \"unsafe\"\n{{if .}}import \"C\"\n{{end}}\n\n// struct MODULEINFO from the Windows SDK\ntype moduleinfo struct {\n\tBaseOfDll uintptr\n\tSizeOfImage uint32\n\tEntryPoint uintptr\n}\n\nfunc add(p unsafe.Pointer, x uintptr) unsafe.Pointer {\n\treturn unsafe.Pointer(uintptr(p) + x)\n}\n\nfunc funcPC(f interface{}) uintptr {\n\tvar a uintptr\n\treturn **(**uintptr)(add(unsafe.Pointer(&f), unsafe.Sizeof(a)))\n}\n\nfunc main() {\n\tkernel32 := syscall.MustLoadDLL(\"kernel32.dll\")\n\tpsapi := syscall.MustLoadDLL(\"psapi.dll\")\n\tgetModuleHandle := kernel32.MustFindProc(\"GetModuleHandleW\")\n\tgetCurrentProcess := kernel32.MustFindProc(\"GetCurrentProcess\")\n\tgetModuleInformation := psapi.MustFindProc(\"GetModuleInformation\")\n\n\tprocHandle, _, _ := getCurrentProcess.Call()\n\tmoduleHandle, _, err := getModuleHandle.Call(0)\n\tif moduleHandle == 0 {\n\t\tpanic(fmt.Sprintf(\"GetModuleHandle() failed: %d\", err))\n\t}\n\n\tvar info moduleinfo\n\tret, _, err := getModuleInformation.Call(procHandle, moduleHandle,\n\t\tuintptr(unsafe.Pointer(&info)), unsafe.Sizeof(info))\n\n\tif ret == 0 {\n\t\tpanic(fmt.Sprintf(\"GetModuleInformation() failed: %d\", err))\n\t}\n\n\toffset := funcPC(main) - info.BaseOfDll\n\tfmt.Printf(\"base=0x%x\\n\", info.BaseOfDll)\n\tfmt.Printf(\"main=%p\\n\", main)\n\tfmt.Printf(\"offset=0x%x\\n\", offset)\n}\n"

export function test_building_windows_gui(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::GOOS != "windows" {
        t.common.skip("skipping windows only test")
    }
    let tmpdir = t.common.temp_dir()
    let src = filepath::join(tmpdir, "a.go")
    {
        let err = os::write_file(src, "package main; func main() {}" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let exe = filepath::join(tmpdir, "a.exe")
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-ldflags", "-H=windowsgui", "-o", exe, src)
    let (out, mutable err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("building test executable failed: %s %s", err, out)
    }
    let mutable f: &File = nil
    (f, err) = open(exe)
    if err != nil {
        t.common.fatal(err)
    }
    defer f.close()
    when f.optional_header is {
        &OptionalHeader32 as oh => {
            if oh.subsystem != IMAGE_SUBSYSTEM_WINDOWS_GUI {
                t.common.errorf("unexpected Subsystem value: have %d, but want %d", oh.subsystem, IMAGE_SUBSYSTEM_WINDOWS_GUI)
            }
        }
        &OptionalHeader64 as oh => {
            if oh.subsystem != IMAGE_SUBSYSTEM_WINDOWS_GUI {
                t.common.errorf("unexpected Subsystem value: have %d, but want %d", oh.subsystem, IMAGE_SUBSYSTEM_WINDOWS_GUI)
            }
        }
        _ => {
            t.common.fatalf("unexpected OptionalHeader type: have %T, but want *pe.OptionalHeader32 or *pe.OptionalHeader64", oh)
        }
    }
}

export function test_import_table_in_unknown_section(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        t.common.skip("skipping Windows-only test")
    }
    // ws2_32.dll import table is located in ".rdata" section,
    // so it is good enough to test issue #16103.
    const FILENAME = "ws2_32.dll"
    let (path, mutable err) = exec::look_path(FILENAME)
    if err != nil {
        t.common.fatalf("unable to locate required file %q in search path: %s", FILENAME, err)
    }
    let mutable f: &File = nil
    (f, err) = open(path)
    if err != nil {
        t.common.error(err)
    }
    defer f.close()
    let mutable symbols: [string] = nil
    (symbols, err) = f.imported_symbols()
    if err != nil {
        t.common.error(err)
    }
    if symbols.length() == 0 {
        t.common.fatalf("unable to locate any imported symbols within file %q.", path)
    }
}

export function test_invalid_optional_header_magic(mutable t: &testing::T) {
    let data = ("\x00\x00\x00\x0000000\x00\x00\x00\x00\x00\x00\x000000" + "00000000000000000000" + "000000000\x00\x00\x0000000000" + "00000000000000000000" + "0000000000000000") as [byte]
    let (_, err) = new_file(bytes::new_reader(data))
    if err == nil {
        t.common.fatal("NewFile succeeded unexpectedly")
    }
}

export function test_imported_symbols_no_panic_missing_optional_header(mutable t: &testing::T) {
    let (data, mutable err) = os::read_file("testdata/gcc-amd64-mingw-obj")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable f: &File = nil
    (f, err) = new_file(bytes::new_reader(data))
    if err != nil {
        t.common.fatal(err)
    }
    if f.optional_header != nil {
        t.common.fatal("expected f.OptionalHeader to be nil, received non-nil optional header")
    }
    let mutable syms: [string] = nil
    (syms, err) = f.imported_symbols()
    if err != nil {
        t.common.fatal(err)
    }
    if syms.length() != 0 {
        t.common.fatalf("expected len(syms) == 0, received len(syms) = %d", syms.length())
    }
}

export function test_imported_symbols_no_panic_with_slice_out_of_bound(mutable t: &testing::T) {
    let data = ("L\x01\b\x00regi\x00\x00\x00\x00\x00\x00\x00\x00\xe0\x00\x0f\x03" + "\v\x01\x02\x18\x00\x0e\x00\x00\x00\x1e\x00\x00\x00\x02\x00\x00\x80\x12\x00\x00" + "\x00\x10\x00\x00\x00 \x00\x00\x00\x00@\x00\x00\x10\x00\x00\x00\x02\x00\x00" + "\x04\x00\x00\x00\x01\x00\x00\x00\x04\x00\x00\x00\x00\x00\x00\x00\x00\x90\x00\x00" + "\x00\x04\x00\x00\x06S\x00\x00\x03\x00\x00\x00\x00\x00 \x00\x00\x10\x00\x00" + "\x00\x00\x10\x00\x00\x10\x00\x00\x00\x00\x00\x00\x10\x00\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00`\x00\x00x\x03\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x04\x80\x00\x00\x18\x00\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xb8`\x00\x00|\x00\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\x00\x00\x00\x00.text\x00\x00\x00d\f\x00\x00\x00\x10\x00\x00" + "\x00\x0e\x00\x00\x00\x04\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "`\x00P`.data\x00\x00\x00\x10\x00\x00\x00\x00 \x00\x00" + "\x00\x02\x00\x00\x00\x12\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "@\x000\xc0.rdata\x00\x004\x01\x00\x00\x000\x00\x00" + "\x00\x02\x00\x00\x00\x14\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "@\x000@.eh_fram\xa0\x03\x00\x00\x00@\x00\x00" + "\x00\x04\x00\x00\x00\x16\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "@\x000@.bss\x00\x00\x00\x00`\x00\x00\x00\x00P\x00\x00" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00" + "\x80\x000\xc0.idata\x00\x00x\x03\x00\x00\x00`\x00\x00" + "\x04\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00@\x00" + "0\xc0.CRT\x00\x00\x00\x00\x18\x00\x00\x00\x00p\x00\x00\x00\x02" + "\x00\x00\x00\x1e\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00@\x00" + "0\xc0.tls\x00\x00\x00\x00 \x00\x00\x00\x00\x80\x00\x00\x00\x02" + "\x00\x00\x00 \x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x001\xc9" + "H\x895\x1d") as [byte]
    let (mutable f, mutable err) = new_file(bytes::new_reader(data))
    if err != nil {
        t.common.fatal(err)
    }
    let mutable syms: [string] = nil
    (syms, err) = f.imported_symbols()
    if err != nil {
        t.common.fatal(err)
    }
    if syms.length() != 0 {
        t.common.fatalf("expected len(syms) == 0, received len(syms) = %d", syms.length())
    }
}
