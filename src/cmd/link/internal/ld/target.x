// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/target.go
module ld

import cmd.internal.objabi
import cmd.internal.sys
import encoding.binary

// Target holds the configuration we're building for.
export struct Target {
    export arch: &sys::Arch,
    export head_type: objabi::HeadType,
    export link_mode: LinkMode,
    export build_mode: BuildMode,
    link_shared: boolean,
    can_use_plugins_field: boolean,
    export is_elf: boolean,
}

export function (t: &Target).is_exe() -> boolean {
    return t.build_mode == BUILD_MODE_EXE
}

export function (t: &Target).is_shared() -> boolean {
    return t.build_mode == BUILD_MODE_SHARED
}

export function (t: &Target).is_plugin() -> boolean {
    return t.build_mode == BUILD_MODE_PLUGIN
}

export function (t: &Target).is_internal() -> boolean {
    return t.link_mode == LINK_INTERNAL
}

export function (t: &Target).is_external() -> boolean {
    return t.link_mode == LINK_EXTERNAL
}

export function (t: &Target).is_pie() -> boolean {
    return t.build_mode == BUILD_MODE_PIE
}

export function (t: &Target).is_shared_go_link() -> boolean {
    return t.link_shared
}

export function (t: &Target).can_use_plugins() -> boolean {
    return t.can_use_plugins_field
}

export function (mutable t: &Target).is_elf_inner() -> boolean {
    t.must_set_head_type()
    return t.is_elf
}

export function (mutable t: &Target).is_dynlinking_go() -> boolean {
    return t.is_shared() or t.is_shared_go_link() or t.is_plugin() or t.can_use_plugins()
}

// Target.use_relro reports whether to make use of "read only relocations" aka
// relro.
export function (mutable t: &Target).use_relro() -> boolean {
    when t.build_mode is {
        BUILD_MODE_C_ARCHIVE | BUILD_MODE_C_SHARED | BUILD_MODE_SHARED | BUILD_MODE_PIE | BUILD_MODE_PLUGIN => {
            return t.is_elf or t.head_type == objabi::HAIX or t.head_type == objabi::HDARWIN
        }
        _ => {
            if t.head_type == objabi::HDARWIN and t.is_arm64() {
                return true
            }
            return t.link_shared or (t.head_type == objabi::HAIX and t.link_mode == LINK_EXTERNAL)
        }
    }
}

export function (t: &Target).is386() -> boolean {
    return t.arch.family == sys::I386
}

export function (t: &Target).is_arm() -> boolean {
    return t.arch.family == sys::ARM
}

export function (t: &Target).is_arm64() -> boolean {
    return t.arch.family == sys::ARM64
}

export function (t: &Target).is_amd64() -> boolean {
    return t.arch.family == sys::AMD64
}

export function (t: &Target).is_mips() -> boolean {
    return t.arch.family == sys::MIPS
}

export function (t: &Target).is_mips64() -> boolean {
    return t.arch.family == sys::MIPS64
}

export function (t: &Target).is_loong64() -> boolean {
    return t.arch.family == sys::LOONG64
}

export function (t: &Target).is_ppc64() -> boolean {
    return t.arch.family == sys::PPC64
}

export function (t: &Target).is_riscv64() -> boolean {
    return t.arch.family == sys::RISCV64
}

export function (t: &Target).is_s390_x() -> boolean {
    return t.arch.family == sys::S390_X
}

export function (t: &Target).is_wasm() -> boolean {
    return t.arch.family == sys::WASM
}

export function (mutable t: &Target).is_linux() -> boolean {
    t.must_set_head_type()
    return t.head_type == objabi::HLINUX
}

export function (mutable t: &Target).is_darwin() -> boolean {
    t.must_set_head_type()
    return t.head_type == objabi::HDARWIN
}

export function (mutable t: &Target).is_windows() -> boolean {
    t.must_set_head_type()
    return t.head_type == objabi::HWINDOWS
}

export function (mutable t: &Target).is_plan9() -> boolean {
    t.must_set_head_type()
    return t.head_type == objabi::HPLAN9
}

export function (mutable t: &Target).is_aix() -> boolean {
    t.must_set_head_type()
    return t.head_type == objabi::HAIX
}

export function (mutable t: &Target).is_solaris() -> boolean {
    t.must_set_head_type()
    return t.head_type == objabi::HSOLARIS
}

export function (mutable t: &Target).is_netbsd() -> boolean {
    t.must_set_head_type()
    return t.head_type == objabi::HNETBSD
}

export function (mutable t: &Target).is_openbsd() -> boolean {
    t.must_set_head_type()
    return t.head_type == objabi::HOPENBSD
}

export function (mutable t: &Target).is_freebsd() -> boolean {
    t.must_set_head_type()
    return t.head_type == objabi::HFREEBSD
}

function (t: &Target).must_set_head_type() {
    if t.head_type == objabi::HUNKNOWN {
        panic("HeadType is not set")
    }
}

export function (t: &Target).is_big_endian() -> boolean {
    return t.arch.byte_order == binary::big_endian
}

export function (mutable t: &Target).uses_libc() -> boolean {
    t.must_set_head_type()
    when t.head_type is {
        objabi::HAIX | objabi::HDARWIN | objabi::HOPENBSD | objabi::HSOLARIS | objabi::HWINDOWS => {
            return true
        }
    }
    return false
}
