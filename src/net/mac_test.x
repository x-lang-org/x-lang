// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/mac_test.x
module net

import reflect
import strings
import testing

let parse_mac_tests: [struct { in: string, out: HardwareAddr, err: string }] = [
    struct { in: string, out: HardwareAddr, err: string } { in: "00:00:5e:00:53:01", out: HardwareAddr { 0x00, 0x00, 0x5e, 0x00, 0x53, 0x01 }, err: "" },
    struct { in: string, out: HardwareAddr, err: string } { in: "00-00-5e-00-53-01", out: HardwareAddr { 0x00, 0x00, 0x5e, 0x00, 0x53, 0x01 }, err: "" },
    struct { in: string, out: HardwareAddr, err: string } { in: "0000.5e00.5301", out: HardwareAddr { 0x00, 0x00, 0x5e, 0x00, 0x53, 0x01 }, err: "" },
    struct { in: string, out: HardwareAddr, err: string } { in: "00005e005301", out: HardwareAddr { 0x00, 0x00, 0x5e, 0x00, 0x53, 0x01 }, err: "" },
    struct { in: string, out: HardwareAddr, err: string } { in: "02:00:5e:10:00:00:00:01", out: HardwareAddr { 0x02, 0x00, 0x5e, 0x10, 0x00, 0x00, 0x00, 0x01 }, err: "" },
    struct { in: string, out: HardwareAddr, err: string } { in: "02-00-5e-10-00-00-00-01", out: HardwareAddr { 0x02, 0x00, 0x5e, 0x10, 0x00, 0x00, 0x00, 0x01 }, err: "" },
    struct { in: string, out: HardwareAddr, err: string } { in: "0200.5e10.0000.0001", out: HardwareAddr { 0x02, 0x00, 0x5e, 0x10, 0x00, 0x00, 0x00, 0x01 }, err: "" },
    struct { in: string, out: HardwareAddr, err: string } { in: "02005e1000000001", out: HardwareAddr { 0x02, 0x00, 0x5e, 0x10, 0x00, 0x00, 0x00, 0x01 }, err: "" },
    struct { in: string, out: HardwareAddr, err: string } { in: "00:00:00:00:fe:80:00:00:00:00:00:00:02:00:5e:10:00:00:00:01", out: HardwareAddr { 0x00, 0x00, 0x00, 0x00, 0xfe, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x02, 0x00, 0x5e, 0x10, 0x00, 0x00, 0x00, 0x01 }, err: "" },
    struct { in: string, out: HardwareAddr, err: string } { in: "00-00-00-00-fe-80-00-00-00-00-00-00-02-00-5e-10-00-00-00-01", out: HardwareAddr { 0x00, 0x00, 0x00, 0x00, 0xfe, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x02, 0x00, 0x5e, 0x10, 0x00, 0x00, 0x00, 0x01 }, err: "" },
    struct { in: string, out: HardwareAddr, err: string } { in: "0000.0000.fe80.0000.0000.0000.0200.5e10.0000.0001", out: HardwareAddr { 0x00, 0x00, 0x00, 0x00, 0xfe, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x02, 0x00, 0x5e, 0x10, 0x00, 0x00, 0x00, 0x01 }, err: "" },
    struct { in: string, out: HardwareAddr, err: string } { in: "00000000fe8000000000000002005e1000000001", out: HardwareAddr { 0x00, 0x00, 0x00, 0x00, 0xfe, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x02, 0x00, 0x5e, 0x10, 0x00, 0x00, 0x00, 0x01 }, err: "" },
    struct { in: string, out: HardwareAddr, err: string } { in: "ab:cd:ef:AB:CD:EF", out: HardwareAddr { 0xab, 0xcd, 0xef, 0xab, 0xcd, 0xef }, err: "" },
    struct { in: string, out: HardwareAddr, err: string } { in: "ab:cd:ef:AB:CD:EF:ab:cd", out: HardwareAddr { 0xab, 0xcd, 0xef, 0xab, 0xcd, 0xef, 0xab, 0xcd }, err: "" },
    struct { in: string, out: HardwareAddr, err: string } { in: "ab:cd:ef:AB:CD:EF:ab:cd:ef:AB:CD:EF:ab:cd:ef:AB:CD:EF:ab:cd", out: HardwareAddr { 0xab, 0xcd, 0xef, 0xab, 0xcd, 0xef, 0xab, 0xcd, 0xef, 0xab, 0xcd, 0xef, 0xab, 0xcd, 0xef, 0xab, 0xcd, 0xef, 0xab, 0xcd }, err: "" },
    struct { in: string, out: HardwareAddr, err: string } { in: "01.02.03.04.05.06", out: nil, err: "invalid MAC address" },
    struct { in: string, out: HardwareAddr, err: string } { in: "01:02:03:04:05:06:", out: nil, err: "invalid MAC address" },
    struct { in: string, out: HardwareAddr, err: string } { in: "x1:02:03:04:05:06", out: nil, err: "invalid MAC address" },
    struct { in: string, out: HardwareAddr, err: string } { in: "01002:03:04:05:06", out: nil, err: "invalid MAC address" },
    struct { in: string, out: HardwareAddr, err: string } { in: "01:02003:04:05:06", out: nil, err: "invalid MAC address" },
    struct { in: string, out: HardwareAddr, err: string } { in: "01:02:03004:05:06", out: nil, err: "invalid MAC address" },
    struct { in: string, out: HardwareAddr, err: string } { in: "01:02:03:04005:06", out: nil, err: "invalid MAC address" },
    struct { in: string, out: HardwareAddr, err: string } { in: "01:02:03:04:05006", out: nil, err: "invalid MAC address" },
    struct { in: string, out: HardwareAddr, err: string } { in: "01-02:03:04:05:06", out: nil, err: "invalid MAC address" },
    struct { in: string, out: HardwareAddr, err: string } { in: "01:02-03-04-05-06", out: nil, err: "invalid MAC address" },
    struct { in: string, out: HardwareAddr, err: string } { in: "0123:4567:89AF", out: nil, err: "invalid MAC address" },
    struct { in: string, out: HardwareAddr, err: string } { in: "0123-4567-89AF", out: nil, err: "invalid MAC address" },
    struct { in: string, out: HardwareAddr, err: string } { in: "0123456789AF0", out: nil, err: "invalid MAC address" }
]

export function test_parse_mac(mutable t: &testing::T) {
    let match = function(err: Error, s: string) -> boolean {
        if s == "" {
            return err == nil
        }
        return err != nil and strings::contains(err.error(), s)
    }
    for (i, tt) in parse_mac_tests {
        let (out, err) = parse_mac(tt.in)
        if not reflect::deep_equal(out, tt.out) or not match(err, tt.err) {
            t.errorf("ParseMAC(%q) = %v, %v, want %v, %v", tt.in, out, err, tt.out, tt.err)
        }
        if tt.err == "" {
            let s = out.string()
            let (out2, err) = parse_mac(s)
            if err != nil {
                t.errorf("%d. ParseMAC(%q) = %v", i, s, err)
                continue
            }
            if not reflect::deep_equal(out2, out) {
                t.errorf("%d. ParseMAC(%q) = %v, want %v", i, s, out2, out)
            }
        }
    }
}
