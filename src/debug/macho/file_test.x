// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/macho/file_test.go
module macho

import bytes
import internal.obscuretestdata
import io
import reflect
import slices
import testing

struct FileTest {
    file: string,
    hdr: FileHeader,
    loads: [any],
    sections: [&SectionHeader],
    relocations: {string: [Reloc]},
    imported_syms: [string],
}

let mutable file_tests: [FileTest] = [FileTest {
    file: "testdata/gcc-386-darwin-exec.base64",
    hdr: FileHeader { magic: 0xfeedface, cpu: CPU386, sub_cpu: 0x3, type: 0x2, ncmd: 0xc, cmdsz: 0x3c0, flags: 0x85 },
    loads: [&SegmentHeader {
        cmd: LOAD_CMD_SEGMENT,
        len: 0x38,
        name: "__PAGEZERO",
        addr: 0x0,
        memsz: 0x1000,
        offset: 0x0,
        filesz: 0x0,
        maxprot: 0x0,
        prot: 0x0,
        nsect: 0x0,
        flag: 0x0,
    }, &SegmentHeader {
        cmd: LOAD_CMD_SEGMENT,
        len: 0xc0,
        name: "__TEXT",
        addr: 0x1000,
        memsz: 0x1000,
        offset: 0x0,
        filesz: 0x1000,
        maxprot: 0x7,
        prot: 0x5,
        nsect: 0x2,
        flag: 0x0,
    }, &SegmentHeader {
        cmd: LOAD_CMD_SEGMENT,
        len: 0xc0,
        name: "__DATA",
        addr: 0x2000,
        memsz: 0x1000,
        offset: 0x1000,
        filesz: 0x1000,
        maxprot: 0x7,
        prot: 0x3,
        nsect: 0x2,
        flag: 0x0,
    }, &SegmentHeader {
        cmd: LOAD_CMD_SEGMENT,
        len: 0x7c,
        name: "__IMPORT",
        addr: 0x3000,
        memsz: 0x1000,
        offset: 0x2000,
        filesz: 0x1000,
        maxprot: 0x7,
        prot: 0x7,
        nsect: 0x1,
        flag: 0x0,
    }, &SegmentHeader {
        cmd: LOAD_CMD_SEGMENT,
        len: 0x38,
        name: "__LINKEDIT",
        addr: 0x4000,
        memsz: 0x1000,
        offset: 0x3000,
        filesz: 0x12c,
        maxprot: 0x7,
        prot: 0x1,
        nsect: 0x0,
        flag: 0x0,
    }, nil, nil, nil, nil, nil, &Dylib {
        load_bytes: nil,
        name: "/usr/lib/libgcc_s.1.dylib",
        time: 0x2,
        current_version: 0x10000,
        compat_version: 0x10000,
    }, &Dylib {
        load_bytes: nil,
        name: "/usr/lib/libSystem.B.dylib",
        time: 0x2,
        current_version: 0x6f0104,
        compat_version: 0x10000,
    }],
    sections: [&SectionHeader {
        name: "__text",
        seg: "__TEXT",
        addr: 0x1f68,
        size: 0x88,
        offset: 0xf68,
        align: 0x2,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x80000400,
    }, &SectionHeader {
        name: "__cstring",
        seg: "__TEXT",
        addr: 0x1ff0,
        size: 0xd,
        offset: 0xff0,
        align: 0x0,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x2,
    }, &SectionHeader {
        name: "__data",
        seg: "__DATA",
        addr: 0x2000,
        size: 0x14,
        offset: 0x1000,
        align: 0x2,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x0,
    }, &SectionHeader {
        name: "__dyld",
        seg: "__DATA",
        addr: 0x2014,
        size: 0x1c,
        offset: 0x1014,
        align: 0x2,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x0,
    }, &SectionHeader {
        name: "__jump_table",
        seg: "__IMPORT",
        addr: 0x3000,
        size: 0xa,
        offset: 0x2000,
        align: 0x6,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x4000008,
    }],
    relocations: nil,
    imported_syms: nil,
}, FileTest {
    file: "testdata/gcc-amd64-darwin-exec.base64",
    hdr: FileHeader { magic: 0xfeedfacf, cpu: CPU_AMD64, sub_cpu: 0x80000003, type: 0x2, ncmd: 0xb, cmdsz: 0x568, flags: 0x85 },
    loads: [&SegmentHeader {
        cmd: LOAD_CMD_SEGMENT64,
        len: 0x48,
        name: "__PAGEZERO",
        addr: 0x0,
        memsz: 0x100000000,
        offset: 0x0,
        filesz: 0x0,
        maxprot: 0x0,
        prot: 0x0,
        nsect: 0x0,
        flag: 0x0,
    }, &SegmentHeader {
        cmd: LOAD_CMD_SEGMENT64,
        len: 0x1d8,
        name: "__TEXT",
        addr: 0x100000000,
        memsz: 0x1000,
        offset: 0x0,
        filesz: 0x1000,
        maxprot: 0x7,
        prot: 0x5,
        nsect: 0x5,
        flag: 0x0,
    }, &SegmentHeader {
        cmd: LOAD_CMD_SEGMENT64,
        len: 0x138,
        name: "__DATA",
        addr: 0x100001000,
        memsz: 0x1000,
        offset: 0x1000,
        filesz: 0x1000,
        maxprot: 0x7,
        prot: 0x3,
        nsect: 0x3,
        flag: 0x0,
    }, &SegmentHeader {
        cmd: LOAD_CMD_SEGMENT64,
        len: 0x48,
        name: "__LINKEDIT",
        addr: 0x100002000,
        memsz: 0x1000,
        offset: 0x2000,
        filesz: 0x140,
        maxprot: 0x7,
        prot: 0x1,
        nsect: 0x0,
        flag: 0x0,
    }, nil, nil, nil, nil, nil, &Dylib {
        load_bytes: nil,
        name: "/usr/lib/libgcc_s.1.dylib",
        time: 0x2,
        current_version: 0x10000,
        compat_version: 0x10000,
    }, &Dylib {
        load_bytes: nil,
        name: "/usr/lib/libSystem.B.dylib",
        time: 0x2,
        current_version: 0x6f0104,
        compat_version: 0x10000,
    }],
    sections: [&SectionHeader {
        name: "__text",
        seg: "__TEXT",
        addr: 0x100000f14,
        size: 0x6d,
        offset: 0xf14,
        align: 0x2,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x80000400,
    }, &SectionHeader {
        name: "__symbol_stub1",
        seg: "__TEXT",
        addr: 0x100000f81,
        size: 0xc,
        offset: 0xf81,
        align: 0x0,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x80000408,
    }, &SectionHeader {
        name: "__stub_helper",
        seg: "__TEXT",
        addr: 0x100000f90,
        size: 0x18,
        offset: 0xf90,
        align: 0x2,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x0,
    }, &SectionHeader {
        name: "__cstring",
        seg: "__TEXT",
        addr: 0x100000fa8,
        size: 0xd,
        offset: 0xfa8,
        align: 0x0,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x2,
    }, &SectionHeader {
        name: "__eh_frame",
        seg: "__TEXT",
        addr: 0x100000fb8,
        size: 0x48,
        offset: 0xfb8,
        align: 0x3,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x6000000b,
    }, &SectionHeader {
        name: "__data",
        seg: "__DATA",
        addr: 0x100001000,
        size: 0x1c,
        offset: 0x1000,
        align: 0x3,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x0,
    }, &SectionHeader {
        name: "__dyld",
        seg: "__DATA",
        addr: 0x100001020,
        size: 0x38,
        offset: 0x1020,
        align: 0x3,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x0,
    }, &SectionHeader {
        name: "__la_symbol_ptr",
        seg: "__DATA",
        addr: 0x100001058,
        size: 0x10,
        offset: 0x1058,
        align: 0x2,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x7,
    }],
    relocations: nil,
    imported_syms: nil,
}, FileTest {
    file: "testdata/gcc-amd64-darwin-exec-debug.base64",
    hdr: FileHeader { magic: 0xfeedfacf, cpu: CPU_AMD64, sub_cpu: 0x80000003, type: 0xa, ncmd: 0x4, cmdsz: 0x5a0, flags: 0 },
    loads: [nil, &SegmentHeader {
        cmd: LOAD_CMD_SEGMENT64,
        len: 0x1d8,
        name: "__TEXT",
        addr: 0x100000000,
        memsz: 0x1000,
        offset: 0x0,
        filesz: 0x0,
        maxprot: 0x7,
        prot: 0x5,
        nsect: 0x5,
        flag: 0x0,
    }, &SegmentHeader {
        cmd: LOAD_CMD_SEGMENT64,
        len: 0x138,
        name: "__DATA",
        addr: 0x100001000,
        memsz: 0x1000,
        offset: 0x0,
        filesz: 0x0,
        maxprot: 0x7,
        prot: 0x3,
        nsect: 0x3,
        flag: 0x0,
    }, &SegmentHeader {
        cmd: LOAD_CMD_SEGMENT64,
        len: 0x278,
        name: "__DWARF",
        addr: 0x100002000,
        memsz: 0x1000,
        offset: 0x1000,
        filesz: 0x1bc,
        maxprot: 0x7,
        prot: 0x3,
        nsect: 0x7,
        flag: 0x0,
    }],
    sections: [&SectionHeader {
        name: "__text",
        seg: "__TEXT",
        addr: 0x100000f14,
        size: 0x0,
        offset: 0x0,
        align: 0x2,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x80000400,
    }, &SectionHeader {
        name: "__symbol_stub1",
        seg: "__TEXT",
        addr: 0x100000f81,
        size: 0x0,
        offset: 0x0,
        align: 0x0,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x80000408,
    }, &SectionHeader {
        name: "__stub_helper",
        seg: "__TEXT",
        addr: 0x100000f90,
        size: 0x0,
        offset: 0x0,
        align: 0x2,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x0,
    }, &SectionHeader {
        name: "__cstring",
        seg: "__TEXT",
        addr: 0x100000fa8,
        size: 0x0,
        offset: 0x0,
        align: 0x0,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x2,
    }, &SectionHeader {
        name: "__eh_frame",
        seg: "__TEXT",
        addr: 0x100000fb8,
        size: 0x0,
        offset: 0x0,
        align: 0x3,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x6000000b,
    }, &SectionHeader {
        name: "__data",
        seg: "__DATA",
        addr: 0x100001000,
        size: 0x0,
        offset: 0x0,
        align: 0x3,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x0,
    }, &SectionHeader {
        name: "__dyld",
        seg: "__DATA",
        addr: 0x100001020,
        size: 0x0,
        offset: 0x0,
        align: 0x3,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x0,
    }, &SectionHeader {
        name: "__la_symbol_ptr",
        seg: "__DATA",
        addr: 0x100001058,
        size: 0x0,
        offset: 0x0,
        align: 0x2,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x7,
    }, &SectionHeader {
        name: "__debug_abbrev",
        seg: "__DWARF",
        addr: 0x100002000,
        size: 0x36,
        offset: 0x1000,
        align: 0x0,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x0,
    }, &SectionHeader {
        name: "__debug_aranges",
        seg: "__DWARF",
        addr: 0x100002036,
        size: 0x30,
        offset: 0x1036,
        align: 0x0,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x0,
    }, &SectionHeader {
        name: "__debug_frame",
        seg: "__DWARF",
        addr: 0x100002066,
        size: 0x40,
        offset: 0x1066,
        align: 0x0,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x0,
    }, &SectionHeader {
        name: "__debug_info",
        seg: "__DWARF",
        addr: 0x1000020a6,
        size: 0x54,
        offset: 0x10a6,
        align: 0x0,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x0,
    }, &SectionHeader {
        name: "__debug_line",
        seg: "__DWARF",
        addr: 0x1000020fa,
        size: 0x47,
        offset: 0x10fa,
        align: 0x0,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x0,
    }, &SectionHeader {
        name: "__debug_pubnames",
        seg: "__DWARF",
        addr: 0x100002141,
        size: 0x1b,
        offset: 0x1141,
        align: 0x0,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x0,
    }, &SectionHeader {
        name: "__debug_str",
        seg: "__DWARF",
        addr: 0x10000215c,
        size: 0x60,
        offset: 0x115c,
        align: 0x0,
        reloff: 0x0,
        nreloc: 0x0,
        flags: 0x0,
    }],
    relocations: nil,
    imported_syms: nil,
}, FileTest {
    file: "testdata/clang-386-darwin-exec-with-rpath.base64",
    hdr: FileHeader { magic: 0xfeedface, cpu: CPU386, sub_cpu: 0x3, type: 0x2, ncmd: 0x10, cmdsz: 0x42c, flags: 0x1200085 },
    loads: [
        nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
        &Rpath { load_bytes: nil, path: "/my/rpath" }, nil, nil
    ],
    sections: nil,
    relocations: nil,
    imported_syms: nil,
}, FileTest {
    file: "testdata/clang-amd64-darwin-exec-with-rpath.base64",
    hdr: FileHeader {
        magic: 0xfeedfacf,
        cpu: CPU_AMD64,
        sub_cpu: 0x80000003,
        type: 0x2,
        ncmd: 0x10,
        cmdsz: 0x4c8,
        flags: 0x200085,
    },
    loads: [
        nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
        &Rpath { load_bytes: nil, path: "/my/rpath" }, nil, nil
    ],
    sections: nil,
    relocations: nil,
    imported_syms: nil,
}, FileTest {
    file: "testdata/clang-386-darwin.obj.base64",
    hdr: FileHeader { magic: 0xfeedface, cpu: CPU386, sub_cpu: 0x3, type: 0x1, ncmd: 0x4, cmdsz: 0x138, flags: 0x2000 },
    loads: nil,
    sections: nil,
    relocations: { "__text": [Reloc {
        addr: 0x1d,
        type: GENERIC_RELOC_VANILLA as uint8,
        len: 2,
        pcrel: true,
        extern: true,
        value: 1,
        scattered: false,
    }, Reloc { addr: 0xe, type: GENERIC_RELOC_LOCAL_SECTDIFF as uint8, len: 2, pcrel: false, value: 0x2d, scattered: true }, Reloc { addr: 0x0, type: GENERIC_RELOC_PAIR as uint8, len: 2, pcrel: false, value: 0xb, scattered: true }] },
    imported_syms: nil,
}, FileTest {
    file: "testdata/clang-amd64-darwin.obj.base64",
    hdr: FileHeader { magic: 0xfeedfacf, cpu: CPU_AMD64, sub_cpu: 0x3, type: 0x1, ncmd: 0x4, cmdsz: 0x200, flags: 0x2000 },
    loads: nil,
    sections: nil,
    relocations: { "__text": [Reloc { addr: 0x19, type: X86_64_RELOC_BRANCH as uint8, len: 2, pcrel: true, extern: true, value: 1 }, Reloc { addr: 0xb, type: X86_64_RELOC_SIGNED as uint8, len: 2, pcrel: true, extern: false, value: 2 }], "__compact_unwind": [Reloc { addr: 0x0, type: X86_64_RELOC_UNSIGNED as uint8, len: 3, pcrel: false, extern: false, value: 1 }] },
    imported_syms: ["_printf"],
}, FileTest {
    file: "testdata/clang-amd64-darwin-ld-r.obj.base64",
    hdr: FileHeader { magic: 0xfeedfacf, cpu: CPU_AMD64, sub_cpu: 0x3, type: 0x1, ncmd: 0x4, cmdsz: 0x1c0, flags: 0x2000 },
    loads: nil,
    sections: nil,
    relocations: nil,
    imported_syms: ["_printf"],
}]

function reader_at_from_obscured(name: string) -> (io::ReaderAt, Error) {
    let (b, err) = obscuretestdata::read_file(name)
    if err != nil {
        return (nil, err)
    }
    return (bytes::new_reader(b), nil)
}

function open_obscured(name: string) -> (&File, Error) {
    let (ra, mutable err) = reader_at_from_obscured(name)
    if err != nil {
        return (nil, err)
    }
    let mutable ff: &File = nil
    (ff, err) = new_file(ra)
    if err != nil {
        return (nil, err)
    }
    return (ff, nil)
}

function open_fat_obscured(name: string) -> (&FatFile, Error) {
    let (ra, mutable err) = reader_at_from_obscured(name)
    if err != nil {
        return (nil, err)
    }
    let mutable ff: &FatFile = nil
    (ff, err) = new_fat_file(ra)
    if err != nil {
        return (nil, err)
    }
    return (ff, nil)
}

export function test_open(mutable t: &testing::T) {
    for i in 0..<file_tests.length() {
        let tt = &file_tests[i]
        let (mutable f, err) = open_obscured(tt.file)
        if err != nil {
            t.error(err)
            continue
        }
        if not reflect::deep_equal(f.file_header, tt.hdr) {
            t.errorf("open %s:\n\thave %#v\n\twant %#v\n", tt.file, f.file_header, tt.hdr)
            continue
        }
        for (i, l) in f.loads {
            if l.raw().length() < 8 {
                t.errorf("open %s, command %d:\n\tload command %T don't have enough data\n", tt.file, i, l)
            }
        }
        if tt.loads != nil {
            for (i, l) in f.loads {
                if i >= tt.loads.length() {
                    break
                }
                let want = tt.loads[i]
                if want == nil {
                    continue
                }
                {
                    let l = l
                    when l is {
                        &Segment as l => {
                            let have = &l.segment_header
                            if not reflect::deep_equal(have, want) {
                                t.errorf("open %s, command %d:\n\thave %#v\n\twant %#v\n", tt.file, i, have, want)
                            }
                        }
                        &Dylib as l => {
                            let mutable have = l
                            have.load_bytes = nil
                            if not reflect::deep_equal(have, want) {
                                t.errorf("open %s, command %d:\n\thave %#v\n\twant %#v\n", tt.file, i, have, want)
                            }
                        }
                        &Rpath as l => {
                            let mutable have = l
                            have.load_bytes = nil
                            if not reflect::deep_equal(have, want) {
                                t.errorf("open %s, command %d:\n\thave %#v\n\twant %#v\n", tt.file, i, have, want)
                            }
                        }
                        _ => {
                            t.errorf("open %s, command %d: unknown load command\n\thave %#v\n\twant %#v\n", tt.file, i, l, want)
                        }
                    }
                }
            }
            let tn = tt.loads.length()
            let fn = f.loads.length()
            if tn != fn {
                t.errorf("open %s: len(Loads) = %d, want %d", tt.file, fn, tn)
            }
        }
        if tt.sections != nil {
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
        }
        if tt.relocations != nil {
            for (i, sh) in f.sections {
                let have = sh.relocs
                let want = tt.relocations[sh.section_header.name]
                if not reflect::deep_equal(have, want) {
                    t.errorf("open %s, relocations in section %d (%s):\n\thave %#v\n\twant %#v\n", tt.file, i, sh.section_header.name, have, want)
                }
            }
        }
        if tt.imported_syms != nil {
            let (ss, err) = f.imported_symbols()
            if err != nil {
                t.errorf("open %s: fail to read imported symbols: %v", tt.file, err)
            }
            let want = tt.imported_syms
            if not slices::equal(ss, want) {
                t.errorf("open %s: imported symbols differ:\n\thave %v\n\twant %v", tt.file, ss, want)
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

export function test_open_fat(mutable t: &testing::T) {
    let (mutable ff, err) = open_fat_obscured("testdata/fat-gcc-386-amd64-darwin-exec.base64")
    if err != nil {
        t.fatal(err)
    }
    if ff.magic != MAGIC_FAT {
        t.errorf("OpenFat: got magic number %#x, want %#x", ff.magic, MAGIC_FAT)
    }
    if ff.arches.length() != 2 {
        t.errorf("OpenFat: got %d architectures, want 2", ff.arches.length())
    }
    for i in 0..<ff.arches.length() {
        let arch = &ff.arches[i]
        let ft_arch = &file_tests[i]
        if arch.fat_arch_header.cpu != ft_arch.hdr.cpu or arch.fat_arch_header.sub_cpu != ft_arch.hdr.sub_cpu {
            t.errorf("OpenFat: architecture #%d got cpu=%#x subtype=%#x, expected cpu=%#x, subtype=%#x", i, arch.fat_arch_header.cpu, arch.fat_arch_header.sub_cpu, ft_arch.hdr.cpu, ft_arch.hdr.sub_cpu)
        }
        if not reflect::deep_equal(arch.file.file_header, ft_arch.hdr) {
            t.errorf("OpenFat header:\n\tgot %#v\n\twant %#v\n", arch.file.file_header, ft_arch.hdr)
        }
    }
}

export function test_open_fat_failure(mutable t: &testing::T) {
    let mutable filename = "file.go"
    {
        let (_, err) = open_fat(filename)
        if err == nil {
            t.errorf("OpenFat %s: succeeded unexpectedly", filename)
        }
    }
    filename = "testdata/gcc-386-darwin-exec.base64"
    let (ff, err) = open_fat_obscured(filename)
    if err != err_not_fat {
        t.errorf("OpenFat %s: got %v, want ErrNotFat", filename, err)
    }
    if ff != nil {
        t.errorf("OpenFat %s: got %v, want nil", filename, ff)
    }
}

export function test_reloc_type_string(mutable t: &testing::T) {
    if X86_64_RELOC_BRANCH.string() != "X86_64_RELOC_BRANCH" {
        t.errorf("got %v, want %v", X86_64_RELOC_BRANCH.string(), "X86_64_RELOC_BRANCH")
    }
    if X86_64_RELOC_BRANCH.go_string() != "macho.X86_64_RELOC_BRANCH" {
        t.errorf("got %v, want %v", X86_64_RELOC_BRANCH.go_string(), "macho.X86_64_RELOC_BRANCH")
    }
}

export function test_type_string(mutable t: &testing::T) {
    if TYPE_EXEC.string() != "Exec" {
        t.errorf("got %v, want %v", TYPE_EXEC.string(), "Exec")
    }
    if TYPE_EXEC.go_string() != "macho.Exec" {
        t.errorf("got %v, want %v", TYPE_EXEC.go_string(), "macho.Exec")
    }
}

export function test_open_bad_dysym_cmd(mutable t: &testing::T) {
    let (_, err) = open_obscured("testdata/gcc-amd64-darwin-exec-with-bad-dysym.base64")
    if err == nil {
        t.fatal("openObscured did not fail when opening a file with an invalid dynamic symbol table command")
    }
}
