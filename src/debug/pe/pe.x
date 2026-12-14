// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/pe/pe.go
module pe

export struct FileHeader {
    export machine: uint16,
    export number_of_sections: uint16,
    export time_date_stamp: uint32,
    export pointer_to_symbol_table: uint32,
    export number_of_symbols: uint32,
    export size_of_optional_header: uint16,
    export characteristics: uint16,
}

export struct DataDirectory {
    export virtual_address: uint32,
    export size: uint32,
}

export struct OptionalHeader32 {
    export magic: uint16,
    export major_linker_version: uint8,
    export minor_linker_version: uint8,
    export size_of_code: uint32,
    export size_of_initialized_data: uint32,
    export size_of_uninitialized_data: uint32,
    export address_of_entry_point: uint32,
    export base_of_code: uint32,
    export base_of_data: uint32,
    export image_base: uint32,
    export section_alignment: uint32,
    export file_alignment: uint32,
    export major_operating_system_version: uint16,
    export minor_operating_system_version: uint16,
    export major_image_version: uint16,
    export minor_image_version: uint16,
    export major_subsystem_version: uint16,
    export minor_subsystem_version: uint16,
    export win32_version_value: uint32,
    export size_of_image: uint32,
    export size_of_headers: uint32,
    export check_sum: uint32,
    export subsystem: uint16,
    export dll_characteristics: uint16,
    export size_of_stack_reserve: uint32,
    export size_of_stack_commit: uint32,
    export size_of_heap_reserve: uint32,
    export size_of_heap_commit: uint32,
    export loader_flags: uint32,
    export number_of_rva_and_sizes: uint32,
    export data_directory: [DataDirectory; 16],
}

export struct OptionalHeader64 {
    export magic: uint16,
    export major_linker_version: uint8,
    export minor_linker_version: uint8,
    export size_of_code: uint32,
    export size_of_initialized_data: uint32,
    export size_of_uninitialized_data: uint32,
    export address_of_entry_point: uint32,
    export base_of_code: uint32,
    export image_base: uint64,
    export section_alignment: uint32,
    export file_alignment: uint32,
    export major_operating_system_version: uint16,
    export minor_operating_system_version: uint16,
    export major_image_version: uint16,
    export minor_image_version: uint16,
    export major_subsystem_version: uint16,
    export minor_subsystem_version: uint16,
    export win32_version_value: uint32,
    export size_of_image: uint32,
    export size_of_headers: uint32,
    export check_sum: uint32,
    export subsystem: uint16,
    export dll_characteristics: uint16,
    export size_of_stack_reserve: uint64,
    export size_of_stack_commit: uint64,
    export size_of_heap_reserve: uint64,
    export size_of_heap_commit: uint64,
    export loader_flags: uint32,
    export number_of_rva_and_sizes: uint32,
    export data_directory: [DataDirectory; 16],
}

export const IMAGE_FILE_MACHINE_UNKNOWN = 0x0

export const IMAGE_FILE_MACHINE_AM33 = 0x1d3

export const IMAGE_FILE_MACHINE_AMD64 = 0x8664

export const IMAGE_FILE_MACHINE_ARM = 0x1c0

export const IMAGE_FILE_MACHINE_ARMNT = 0x1c4

export const IMAGE_FILE_MACHINE_ARM64 = 0xaa64

export const IMAGE_FILE_MACHINE_EBC = 0xebc

export const IMAGE_FILE_MACHINE_I386 = 0x14c

export const IMAGE_FILE_MACHINE_IA64 = 0x200

export const IMAGE_FILE_MACHINE_LOONGARCH32 = 0x6232

export const IMAGE_FILE_MACHINE_LOONGARCH64 = 0x6264

export const IMAGE_FILE_MACHINE_M32_R = 0x9041

export const IMAGE_FILE_MACHINE_MIPS16 = 0x266

export const IMAGE_FILE_MACHINE_MIPSFPU = 0x366

export const IMAGE_FILE_MACHINE_MIPSFPU16 = 0x466

export const IMAGE_FILE_MACHINE_POWERPC = 0x1f0

export const IMAGE_FILE_MACHINE_POWERPCFP = 0x1f1

export const IMAGE_FILE_MACHINE_R4000 = 0x166

export const IMAGE_FILE_MACHINE_SH3 = 0x1a2

export const IMAGE_FILE_MACHINE_SH3_DSP = 0x1a3

export const IMAGE_FILE_MACHINE_SH4 = 0x1a6

export const IMAGE_FILE_MACHINE_SH5 = 0x1a8

export const IMAGE_FILE_MACHINE_THUMB = 0x1c2

export const IMAGE_FILE_MACHINE_WCEMIPSV2 = 0x169

export const IMAGE_FILE_MACHINE_RISCV32 = 0x5032

export const IMAGE_FILE_MACHINE_RISCV64 = 0x5064

export const IMAGE_FILE_MACHINE_RISCV128 = 0x5128

export const IMAGE_DIRECTORY_ENTRY_EXPORT = 0

export const IMAGE_DIRECTORY_ENTRY_IMPORT = 1

export const IMAGE_DIRECTORY_ENTRY_RESOURCE = 2

export const IMAGE_DIRECTORY_ENTRY_EXCEPTION = 3

export const IMAGE_DIRECTORY_ENTRY_SECURITY = 4

export const IMAGE_DIRECTORY_ENTRY_BASERELOC = 5

export const IMAGE_DIRECTORY_ENTRY_DEBUG = 6

export const IMAGE_DIRECTORY_ENTRY_ARCHITECTURE = 7

export const IMAGE_DIRECTORY_ENTRY_GLOBALPTR = 8

export const IMAGE_DIRECTORY_ENTRY_TLS = 9

export const IMAGE_DIRECTORY_ENTRY_LOAD_CONFIG = 10

export const IMAGE_DIRECTORY_ENTRY_BOUND_IMPORT = 11

export const IMAGE_DIRECTORY_ENTRY_IAT = 12

export const IMAGE_DIRECTORY_ENTRY_DELAY_IMPORT = 13

export const IMAGE_DIRECTORY_ENTRY_COM_DESCRIPTOR = 14

export const IMAGE_FILE_RELOCS_STRIPPED = 0x0001

export const IMAGE_FILE_EXECUTABLE_IMAGE = 0x0002

export const IMAGE_FILE_LINE_NUMS_STRIPPED = 0x0004

export const IMAGE_FILE_LOCAL_SYMS_STRIPPED = 0x0008

export const IMAGE_FILE_AGGRESIVE_WS_TRIM = 0x0010

export const IMAGE_FILE_LARGE_ADDRESS_AWARE = 0x0020

export const IMAGE_FILE_BYTES_REVERSED_LO = 0x0080

export const IMAGE_FILE_32_BIT_MACHINE = 0x0100

export const IMAGE_FILE_DEBUG_STRIPPED = 0x0200

export const IMAGE_FILE_REMOVABLE_RUN_FROM_SWAP = 0x0400

export const IMAGE_FILE_NET_RUN_FROM_SWAP = 0x0800

export const IMAGE_FILE_SYSTEM = 0x1000

export const IMAGE_FILE_DLL = 0x2000

export const IMAGE_FILE_UP_SYSTEM_ONLY = 0x4000

export const IMAGE_FILE_BYTES_REVERSED_HI = 0x8000

export const IMAGE_SUBSYSTEM_UNKNOWN = 0

export const IMAGE_SUBSYSTEM_NATIVE = 1

export const IMAGE_SUBSYSTEM_WINDOWS_GUI = 2

export const IMAGE_SUBSYSTEM_WINDOWS_CUI = 3

export const IMAGE_SUBSYSTEM_OS2_CUI = 5

export const IMAGE_SUBSYSTEM_POSIX_CUI = 7

export const IMAGE_SUBSYSTEM_NATIVE_WINDOWS = 8

export const IMAGE_SUBSYSTEM_WINDOWS_CE_GUI = 9

export const IMAGE_SUBSYSTEM_EFI_APPLICATION = 10

export const IMAGE_SUBSYSTEM_EFI_BOOT_SERVICE_DRIVER = 11

export const IMAGE_SUBSYSTEM_EFI_RUNTIME_DRIVER = 12

export const IMAGE_SUBSYSTEM_EFI_ROM = 13

export const IMAGE_SUBSYSTEM_XBOX = 14

export const IMAGE_SUBSYSTEM_WINDOWS_BOOT_APPLICATION = 16

export const IMAGE_DLLCHARACTERISTICS_HIGH_ENTROPY_VA = 0x0020

export const IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE = 0x0040

export const IMAGE_DLLCHARACTERISTICS_FORCE_INTEGRITY = 0x0080

export const IMAGE_DLLCHARACTERISTICS_NX_COMPAT = 0x0100

export const IMAGE_DLLCHARACTERISTICS_NO_ISOLATION = 0x0200

export const IMAGE_DLLCHARACTERISTICS_NO_SEH = 0x0400

export const IMAGE_DLLCHARACTERISTICS_NO_BIND = 0x0800

export const IMAGE_DLLCHARACTERISTICS_APPCONTAINER = 0x1000

export const IMAGE_DLLCHARACTERISTICS_WDM_DRIVER = 0x2000

export const IMAGE_DLLCHARACTERISTICS_GUARD_CF = 0x4000

export const IMAGE_DLLCHARACTERISTICS_TERMINAL_SERVER_AWARE = 0x8000
