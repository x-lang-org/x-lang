// Derived from Inferno utils/6l/l.h and related files.
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/l.h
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

// Translated from go1.27.5 src/cmd/internal/objabi/head.go
module objabi

import fmt

// HeadType is the executable header type.
export type HeadType = uint8

export const HUNKNOWN: HeadType = 0

export const HDARWIN: HeadType = 1

export const HDRAGONFLY: HeadType = 2

export const HFREEBSD: HeadType = 3

export const HJS: HeadType = 4

export const HLINUX: HeadType = 5

export const HNETBSD: HeadType = 6

export const HOPENBSD: HeadType = 7

export const HPLAN9: HeadType = 8

export const HSOLARIS: HeadType = 9

export const HWASIP1: HeadType = 10

export const HWINDOWS: HeadType = 11

export const HAIX: HeadType = 12

export function (mutable h: &HeadType).set(s: string) -> Error {
    when s is {
        "aix" => {
            *h = HAIX
        }
        "darwin" | "ios" => {
            *h = HDARWIN
        }
        "dragonfly" => {
            *h = HDRAGONFLY
        }
        "freebsd" => {
            *h = HFREEBSD
        }
        "js" => {
            *h = HJS
        }
        "linux" | "android" => {
            *h = HLINUX
        }
        "netbsd" => {
            *h = HNETBSD
        }
        "openbsd" => {
            *h = HOPENBSD
        }
        "plan9" => {
            *h = HPLAN9
        }
        "illumos" | "solaris" => {
            *h = HSOLARIS
        }
        "wasip1" => {
            *h = HWASIP1
        }
        "windows" => {
            *h = HWINDOWS
        }
        _ => {
            return fmt::errorf("invalid headtype: %q", s)
        }
    }
    return nil
}

export function (h: HeadType).string() -> string {
    when h is {
        HAIX => {
            return "aix"
        }
        HDARWIN => {
            return "darwin"
        }
        HDRAGONFLY => {
            return "dragonfly"
        }
        HFREEBSD => {
            return "freebsd"
        }
        HJS => {
            return "js"
        }
        HLINUX => {
            return "linux"
        }
        HNETBSD => {
            return "netbsd"
        }
        HOPENBSD => {
            return "openbsd"
        }
        HPLAN9 => {
            return "plan9"
        }
        HSOLARIS => {
            return "solaris"
        }
        HWASIP1 => {
            return "wasip1"
        }
        HWINDOWS => {
            return "windows"
        }
    }
    return fmt::sprintf("HeadType(%d)", h)
}
