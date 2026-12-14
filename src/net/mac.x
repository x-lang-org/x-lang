// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/mac.go
module net

const HEX_DIGIT = "0123456789abcdef"

// A HardwareAddr represents a physical hardware address.
export type HardwareAddr = [byte]

export function (a: HardwareAddr).string() -> string {
    if a.length() == 0 {
        return ""
    }
    let mutable buf = ([byte])::with_capacity(a.length() * 3 - 1)
    for (i, b) in a {
        if i > 0 {
            buf = buf.appending(':')
        }
        buf = buf.appending(HEX_DIGIT[b >> 4])
        buf = buf.appending(HEX_DIGIT[b & 0xF])
    }
    return buf as string
}

// parse_mac parses s as an IEEE 802 MAC-48, EUI-48, EUI-64, or a 20-octet
// IP over InfiniBand link-layer address using one of the following formats:
// 00:00:5e:00:53:01
// 02:00:5e:10:00:00:00:01
// 00:00:00:00:fe:80:00:00:00:00:00:00:02:00:5e:10:00:00:00:01
// 00-00-5e-00-53-01
// 02-00-5e-10-00-00-00-01
// 00-00-00-00-fe-80-00-00-00-00-00-00-02-00-5e-10-00-00-00-01
// 0000.5e00.5301
// 0200.5e10.0000.0001
// 0000.0000.fe80.0000.0000.0000.0200.5e10.0000.0001
// 00005e005301
export function parse_mac(s: string) -> (HardwareAddr, Error) {
    let mutable hw: HardwareAddr = nil
    if s.length() < 12 {
        jump 'error
    }
    if s[2] == ':' or s[2] == '-' {
        if (s.length() + 1) % 3 != 0 {
            jump 'error
        }
        let n = (s.length() + 1) / 3
        if n != 6 and n != 8 and n != 20 {
            jump 'error
        }
        hw = HardwareAddr::with_length(n)
        {
            let mutable x = 0
            let mutable i = 0
            while i < n {
                let mutable ok: boolean = false
                {
                    (hw[i], ok) = xtoi2(s[x..], s[2])
                    if not ok {
                        jump 'error
                    }
                }
                x += 3
                i += 1
            }
        }
    } else if s[4] == '.' {
        if (s.length() + 1) % 5 != 0 {
            jump 'error
        }
        let n = 2 * (s.length() + 1) / 5
        if n != 6 and n != 8 and n != 20 {
            jump 'error
        }
        hw = HardwareAddr::with_length(n)
        {
            let mutable x = 0
            let mutable i = 0
            while i < n {
                let mutable ok: boolean = false
                {
                    (hw[i], ok) = xtoi2(s[x..<x + 2], 0)
                    if not ok {
                        jump 'error
                    }
                }
                {
                    (hw[i + 1], ok) = xtoi2(s[x + 2..], s[4])
                    if not ok {
                        jump 'error
                    }
                }
                x += 5
                i += 2
            }
        }
    } else {
        if s.length() % 2 != 0 {
            jump 'error
        }
        let n = s.length() / 2
        if n != 6 and n != 8 and n != 20 {
            jump 'error
        }
        hw = HardwareAddr::with_length(s.length() / 2)
        {
            let mutable x = 0
            let mutable i = 0
            while i < n {
                let mutable ok: boolean = false
                {
                    (hw[i], ok) = xtoi2(s[x..<x + 2], 0)
                    if not ok {
                        jump 'error
                    }
                }
                x += 2
                i += 1
            }
        }
    }
    return (hw, nil)
    label 'error:
    return (nil, &AddrError { err: "invalid MAC address", addr: s })
}
