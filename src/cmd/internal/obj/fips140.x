// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// FIPS-140 Verification Support
// 
// # Overview
// 
// For FIPS-140 crypto certification, one of the requirements is that the
// “cryptographic module” perform a power-on self-test that includes
// verification of its code+data at startup, ostensibly to guard against
// corruption. (Like most of FIPS, the actual value here is as questionable
// as it is non-negotiable.) Specifically, at startup we need to compute
// an HMAC-SHA256 of the cryptographic code+data and compare it against a
// build-time HMAC-SHA256 that has been stored in the binary as well.
// This obviously guards against accidental corruption only, not attacks.
// 
// We could compute an HMAC-SHA256 of the entire binary, but that's more
// startup latency than we'd like. (At 500 MB/s, a large 50MB binary
// would incur a 100ms hit.) Also, as we'll see, there are some
// limitations imposed on the code+data being hashed, and it's nice to
// restrict those to the actual cryptographic packages.
// 
// # FIPS Symbol Types
// 
// Since we're not hashing the whole binary, we need to record the parts
// of the binary that contain FIPS code, specifically the part of the
// binary corresponding to the crypto/internal/fips140 package subtree.
// To do that, we create special symbol types STEXTFIPS, SRODATAFIPS,
// SNOPTRDATAFIPS, and SDATAFIPS, which those packages use instead of
// STEXT, SRODATA, SNOPTRDATA, and SDATA. The linker groups symbols by
// their type, so that naturally makes the FIPS parts contiguous within a
// given type. The linker then writes out in a special symbol the start
// and end of each of these FIPS-specific sections, alongside the
// expected HMAC-SHA256 of them. At startup, the crypto/internal/fips140/check
// package has an init function that recomputes the hash and checks it
// against the recorded expectation.
// 
// The first important functionality in this file, then, is converting
// from the standard symbol types to the FIPS symbol types, in the code
// that needs them. Every time an LSym.Type is set, code must call
// [LSym.setFIPSType] to update the Type to a FIPS type if appropriate.
// 
// # Relocation Restrictions
// 
// Of course, for the hashes to match, the FIPS code+data written by the
// linker has to match the FIPS code+data in memory at init time.
// This means that there cannot be an load-time relocations that modify
// the FIPS code+data. In a standard -buildmode=exe build, that's vacuously
// true, since those binaries have no load-time relocations at all.
// For a -buildmode=pie build, there's more to be done.
// Specifically, we have to make sure that all the relocations needed are
// position-independent, so that they can be applied a link time with no
// load-time component. For the code segment (the STEXTFIPS symbols),
// that means only using PC-relative relocations. For the data segment,
// that means basically having no relocations at all. In particular,
// there cannot be R_ADDR relocations.
// 
// For example, consider the compilation of code like the global variables:
// 
// var array = [...]int{10, 20, 30}
// var slice = array[:]
// 
// The standard implementation of these globals is to fill out the array
// values in an SDATA symbol at link time, and then also to fill out the
// slice header at link time as {nil, 3, 3}, along with a relocation to
// fill in the first word of the slice header with the pointer &array at
// load time, once the address of array is known.
// 
// A similar issue happens with:
// 
// var slice = []int{10, 20, 30}
// 
// The compiler invents an anonymous array and then treats the code as in
// the first example. In both cases, a load-time relocation applied
// before the crypto/internal/fips140/check init function would invalidate
// the hash. Instead, we disable the “link time initialization” optimizations
// in the compiler (package staticinit) for the fips packages.
// That way, the slice initialization is deferred to its own init function.
// As long as the package in question imports crypto/internal/fips140/check,
// the hash check will happen before the package's own init function
// runs, and so the hash check will see the slice header written by the
// linker, with a slice base pointer predictably nil instead of the
// unpredictable &array address.
// 
// The details of disabling the static initialization appropriately are
// left to the compiler (see ../../compile/internal/staticinit).
// This file is only concerned with making sure that no hash-invalidating
// relocations sneak into the object files. [LSym.checkFIPSReloc] is called
// for every new relocation in a symbol in a FIPS package (as reported by
// [Link.IsFIPS]) and rejects invalid relocations.
// 
// # FIPS and Non-FIPS Symbols
// 
// The cryptographic code+data must be included in the hash-verified
// data. In general we accomplish that by putting all symbols from
// crypto/internal/fips140/... packages into the hash-verified data.
// But not all.
// 
// Note that wrapper code that layers a Go API atop the cryptographic
// core is unverified. For example, crypto/internal/fips140/sha256 is part of
// the FIPS module and verified but the crypto/sha256 package that wraps
// it is outside the module and unverified. Also, runtime support like
// the implementation of malloc and garbage collection is outside the
// FIPS module. Again, only the core cryptographic code and data is in
// scope for the verification.
// 
// By analogy with these cases, we treat function wrappers like foo·f
// (the function pointer form of func foo) and runtime support data like
// runtime type descriptors, generic dictionaries, stack maps, and
// function argument data as being outside the FIPS module. That's
// important because some of them need to be contiguous with other
// non-FIPS data, and all of them include data relocations that would be
// incompatible with the hash verification.
// 
// # Debugging
// 
// Bugs in the handling of FIPS symbols can be mysterious. It is very
// helpful to narrow the bug down to a specific symbol that causes a
// problem when treated as a FIPS symbol. Rather than work that out
// manually, if “go test strings” is failing, then you can use
// 
// go install golang.org/x/tools/cmd/bisect@latest
// bisect -compile=fips go test strings
// 
// to automatically bisect which symbol triggers the bug.
// 
// # Link-Time Hashing
// 
// The link-time hash preparation is out of scope for this file;
// see ../../link/internal/ld/fips.go for those details.
// 

// Translated from go1.27.5 src/cmd/internal/obj/fips140.go
module obj

import cmd.internal.objabi
import fmt
import internal.bisect
import internal.buildcfg
import log
import os
import strings

const ENABLE_FIPS = true

// Link.is_fips reports whether we are compiling one of the crypto/internal/fips140/... packages.
export function (ctxt: &Link).is_fips() -> boolean {
    if strings::has_suffix(ctxt.pkgpath, "_test") {
        return false
    }
    return ctxt.pkgpath == "crypto/internal/fips140" or strings::has_prefix(ctxt.pkgpath, "crypto/internal/fips140/")
}

// bisect_fips controls bisect-based debugging of FIPS symbol assignment.
let mutable bisect_fips: &bisect::Matcher = nil

// set_fips_debug_hash sets the bisect pattern for debugging FIPS changes.
// The compiler calls this with the pattern set by -d=fipshash=pattern,
// so that if FIPS symbol type conversions are causing problems,
// you can use 'bisect -compile fips go test strings' to identify exactly
// which symbol is not being handled correctly.
export function set_fips_debug_hash(pattern: string) {
    let (m, err) = bisect::new(pattern)
    if err != nil {
        log::fatal(err)
    }
    bisect_fips = m
}

// enable_fips reports whether FIPS should be enabled at all
// on the current buildcfg GOOS and GOARCH.
export function enable_fips() -> boolean {
    if buildcfg::goarch == "wasm" {
        return false
    }
    if buildcfg::goos == "windows" and buildcfg::goarch == "386" {
        return false
    }
    if buildcfg::goos == "aix" {
        return false
    }
    return ENABLE_FIPS
}

// LSym.set_fips_type should be called every time s.Type is set or changed.
// It changes the type to one of the FIPS type (for example, STEXT -> STEXTFIPS) if appropriate.
function (mutable s: &LSym).set_fips_type(mutable ctxt: &Link) {
    if not enable_fips() {
        return
    }
    if strings::has_suffix(ctxt.pkgpath, "_test") {
        return
    }
    if s.attribute.static() {
        if not ctxt.is_fips() {
            return
        }
    } else {
        // Name must begin with crypto/internal/fips140, then dot or slash.
        // The quick check for 'c' before the string compare is probably overkill,
        // but this function is called a fair amount, and we don't want to
        // slow down all the non-FIPS compilations.
        const PREFIX = "crypto/internal/fips140"
        let name = s.name
        if name.length() <= PREFIX.length() or (name[PREFIX.length()] != '.' and name[PREFIX.length()] != '/') or name[0] != 'c' or name[..<PREFIX.length()] != PREFIX {
            return
        }
        if s.type != objabi::STEXT and s.type != objabi::STEXTFIPS {
            if strings::contains(name, ".inittask") or strings::contains(name, ".dict") or strings::contains(name, ".typeAssert") or strings::has_suffix(name, ".arginfo0") or strings::has_suffix(name, ".arginfo1") or strings::has_suffix(name, ".argliveinfo") or strings::has_suffix(name, ".args_stackmap") or strings::has_suffix(name, ".opendefer") or strings::has_suffix(name, ".stkobj") or strings::has_suffix(name, "·f") {
                return
            }
            if s.name == "crypto/internal/fips140/check.linkinfo" {
                return
            }
        }
    }
    if bisect_fips != nil {
        let h = bisect::hash(s.name)
        if bisect_fips.should_print(h) {
            fmt::fprintf(os::stderr, "%v %s (%v)\n", bisect::marker(h), s.name, s.type)
        }
        if not bisect_fips.should_enable(h) {
            return
        }
    }
    when s.type is {
        objabi::STEXT => {
            s.type = objabi::STEXTFIPS
        }
        objabi::SDATA => {
            s.type = objabi::SDATAFIPS
        }
        objabi::SRODATA => {
            s.type = objabi::SRODATAFIPS
        }
        objabi::SNOPTRDATA => {
            s.type = objabi::SNOPTRDATAFIPS
        }
    }
}

// LSym.check_fips_reloc should be called for every relocation applied to s.
// It rejects absolute (non-PC-relative) address relocations when building
// with go build -buildmode=pie (which triggers the compiler's -shared flag),
// because those relocations will be applied before crypto/internal/fips140/check
// can hash-verify the FIPS code+data, which will make the verification fail.
function (s: &LSym).check_fips_reloc(mutable ctxt: &Link, rel: Reloc) {
    if not ctxt.flag_shared {
        return
    }
    when rel.type is {
        objabi::R_INITORDER | objabi::R_KEEP | objabi::R_USEIFACE | objabi::R_USEIFACEMETHOD | objabi::R_USENAMEDMETHOD => {
            return
        }
    }
    if s.type != objabi::STEXTFIPS {
        ctxt.diag("%s: invalid relocation %v in fips data (%v)", s, rel.type, s.type)
        return
    }
    when rel.type is {
        objabi::R_ADDRARM64 | objabi::R_ADDRMIPS | objabi::R_ADDRMIPSU | objabi::R_ADDRMIPSTLS | objabi::R_ADDROFF | objabi::R_ADDRPOWER_GOT | objabi::R_ADDRPOWER_GOT_PCREL34 | objabi::R_ADDRPOWER_PCREL | objabi::R_ADDRPOWER_TOCREL | objabi::R_ADDRPOWER_TOCREL_DS | objabi::R_ADDRPOWER_PCREL34 | objabi::R_ARM64_TLS_LE | objabi::R_ARM64_TLS_IE | objabi::R_ARM64_GOTPCREL | objabi::R_ARM64_GOT | objabi::R_ARM64_PCREL | objabi::R_ARM64_PCREL_LDST8 | objabi::R_ARM64_PCREL_LDST16 | objabi::R_ARM64_PCREL_LDST32 | objabi::R_ARM64_PCREL_LDST64 | objabi::R_CALL | objabi::R_CALLARM | objabi::R_CALLARM64 | objabi::R_CALLIND | objabi::R_CALLLOONG64 | objabi::R_CALLPOWER | objabi::R_GOTPCREL | objabi::R_LOONG64_ADDR_LO | objabi::R_LOONG64_ADDR_HI | objabi::R_LOONG64_ADDR64_LO | objabi::R_LOONG64_ADDR64_HI | objabi::R_LOONG64_ADDR_PCREL20_S2 | objabi::R_LOONG64_CALL36 | objabi::R_LOONG64_TLS_LE_HI | objabi::R_LOONG64_TLS_LE_LO | objabi::R_LOONG64_TLS_IE_HI | objabi::R_LOONG64_TLS_IE_LO | objabi::R_LOONG64_GOT_HI | objabi::R_LOONG64_GOT_LO | objabi::R_LOONG64_GOT64_HI | objabi::R_LOONG64_GOT64_LO | objabi::R_JMP16_LOONG64 | objabi::R_JMP21_LOONG64 | objabi::R_PCREL | objabi::R_PCRELDBL | objabi::R_POWER_TLS_LE | objabi::R_POWER_TLS_IE | objabi::R_POWER_TLS | objabi::R_POWER_TLS_IE_PCREL34 | objabi::R_POWER_TLS_LE_TPREL34 | objabi::R_RISCV_JAL | objabi::R_RISCV_PCREL_ITYPE | objabi::R_RISCV_PCREL_STYPE | objabi::R_RISCV_TLS_IE | objabi::R_RISCV_TLS_LE | objabi::R_RISCV_GOT_HI20 | objabi::R_RISCV_GOT_PCREL_ITYPE | objabi::R_RISCV_PCREL_HI20 | objabi::R_RISCV_PCREL_LO12_I | objabi::R_RISCV_PCREL_LO12_S | objabi::R_RISCV_BRANCH | objabi::R_RISCV_RVC_BRANCH | objabi::R_RISCV_RVC_JUMP | objabi::R_TLS_IE | objabi::R_TLS_LE | objabi::R_WEAKADDROFF => {
            return
        }
        objabi::R_ADDRPOWER | objabi::R_ADDRPOWER_DS | objabi::R_CALLMIPS | objabi::R_JMPMIPS => {
        }
    }
    ctxt.diag("%s: invalid relocation %v in fips code", s, rel.type)
}
