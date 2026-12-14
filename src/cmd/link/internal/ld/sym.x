// Derived from Inferno utils/6l/obj.c and utils/6l/span.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/obj.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/span.c
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
//	Portions Copyright © 2009 The Go Authors. All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

// Translated from go1.27.5 src/cmd/link/internal/ld/sym.go
module ld

import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.loader
import cmd.link.internal.sym
import internal.buildcfg
import log
import runtime

function linknew(arch: &sys::Arch) -> &Link {
    let ler = loader::ErrorReporter { after_error_action: after_error_action }
    let mutable ctxt = &Link {
        target: Target { arch: arch },
        version: sym::SYM_VER_STATIC,
        out_sem: Channel<integer>::new(2 * runtime::gomaxprocs(0)),
        out: new_out_buf(arch),
        library_by_pkg: ({string: &sym::Library})::new(),
        numelfsym: 1,
        error_reporter: ErrorReporter { error_reporter: ler },
        generator_syms: ({loader::Sym: GeneratorFunc})::new(),
    }
    if buildcfg::goarch != arch.name {
        log::fatalf("invalid buildcfg.GOARCH %s (want %s)", buildcfg::goarch, arch.name)
    }
    at_exit(function() {
        if nerrors > 0 {
            ctxt.out.error_close()
            mayberemoveoutfile()
        }
    })
    return ctxt
}

// Link.compute_tls_offset records the thread-local storage offset.
// Not used for Android where the TLS offset is determined at runtime.
function (mutable ctxt: &Link).compute_tls_offset() {
    when ctxt.target.head_type is {
        objabi::HPLAN9 | objabi::HWINDOWS | objabi::HJS | objabi::HWASIP1 | objabi::HAIX => {
            break
        }
        objabi::HLINUX | objabi::HFREEBSD | objabi::HNETBSD | objabi::HOPENBSD | objabi::HDRAGONFLY | objabi::HSOLARIS => {
            ctxt.arch_syms.tlsoffset = -1 * ctxt.target.arch.ptr_size
        }
        objabi::HDARWIN => {
            when ctxt.target.arch.family is {
                sys::AMD64 => {
                    ctxt.arch_syms.tlsoffset = 0x30
                }
                sys::ARM64 => {
                    ctxt.arch_syms.tlsoffset = 0
                }
                _ => {
                    log::fatalf("unknown thread-local storage offset for darwin/%s", ctxt.target.arch.name)
                }
            }
        }
        _ => {
            log::fatalf("unknown thread-local storage offset for %v", ctxt.target.head_type)
        }
    }
}
