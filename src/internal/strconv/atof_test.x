// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/atof_test.go
module strconv_test

import internal.strconv as .
import math
import math.rand
import reflect
import strings
import sync
import testing

struct AtofTest {
    in: string,
    out: string,
    err: Error,
}

let mutable atoftests: [AtofTest] = [
    AtofTest { in: "", out: "0", err: ERR_SYNTAX }, AtofTest { in: "1", out: "1", err: nil },
    AtofTest { in: "+1", out: "1", err: nil },
    AtofTest { in: "1x", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "1.1.", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "1e23", out: "1e+23", err: nil },
    AtofTest { in: "1E23", out: "1e+23", err: nil },
    AtofTest { in: "100000000000000000000000", out: "1e+23", err: nil },
    AtofTest { in: "1e-100", out: "1e-100", err: nil },
    AtofTest { in: "123456700", out: "1.234567e+08", err: nil },
    AtofTest { in: "99999999999999974834176", out: "9.999999999999997e+22", err: nil },
    AtofTest { in: "100000000000000000000001", out: "1.0000000000000001e+23", err: nil },
    AtofTest { in: "100000000000000008388608", out: "1.0000000000000001e+23", err: nil },
    AtofTest { in: "100000000000000016777215", out: "1.0000000000000001e+23", err: nil },
    AtofTest { in: "100000000000000016777216", out: "1.0000000000000003e+23", err: nil },
    AtofTest { in: "-1", out: "-1", err: nil }, AtofTest { in: "-0.1", out: "-0.1", err: nil },
    AtofTest { in: "-0", out: "-0", err: nil },
    AtofTest { in: "1e-20", out: "1e-20", err: nil },
    AtofTest { in: "625e-3", out: "0.625", err: nil },
    AtofTest { in: "0x1p0", out: "1", err: nil }, AtofTest { in: "0x1p1", out: "2", err: nil },
    AtofTest { in: "0x1p-1", out: "0.5", err: nil },
    AtofTest { in: "0x1ep-1", out: "15", err: nil },
    AtofTest { in: "-0x1ep-1", out: "-15", err: nil },
    AtofTest { in: "-0x1_ep-1", out: "-15", err: nil },
    AtofTest { in: "0x1p-200", out: "6.223015277861142e-61", err: nil },
    AtofTest { in: "0x1p200", out: "1.6069380442589903e+60", err: nil },
    AtofTest { in: "0x1fFe2.p0", out: "131042", err: nil },
    AtofTest { in: "0x1fFe2.P0", out: "131042", err: nil },
    AtofTest { in: "-0x2p3", out: "-16", err: nil },
    AtofTest { in: "0x0.fp4", out: "15", err: nil },
    AtofTest { in: "0x0.fp0", out: "0.9375", err: nil },
    AtofTest { in: "0x1e2", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "1p2", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0", out: "0", err: nil }, AtofTest { in: "0e0", out: "0", err: nil },
    AtofTest { in: "-0e0", out: "-0", err: nil }, AtofTest { in: "+0e0", out: "0", err: nil },
    AtofTest { in: "0e-0", out: "0", err: nil }, AtofTest { in: "-0e-0", out: "-0", err: nil },
    AtofTest { in: "+0e-0", out: "0", err: nil }, AtofTest { in: "0e+0", out: "0", err: nil },
    AtofTest { in: "-0e+0", out: "-0", err: nil },
    AtofTest { in: "+0e+0", out: "0", err: nil },
    AtofTest { in: "0e+01234567890123456789", out: "0", err: nil },
    AtofTest { in: "0.00e-01234567890123456789", out: "0", err: nil },
    AtofTest { in: "-0e+01234567890123456789", out: "-0", err: nil },
    AtofTest { in: "-0.00e-01234567890123456789", out: "-0", err: nil },
    AtofTest { in: "0x0p+01234567890123456789", out: "0", err: nil },
    AtofTest { in: "0x0.00p-01234567890123456789", out: "0", err: nil },
    AtofTest { in: "-0x0p+01234567890123456789", out: "-0", err: nil },
    AtofTest { in: "-0x0.00p-01234567890123456789", out: "-0", err: nil },
    AtofTest { in: "0e291", out: "0", err: nil }, AtofTest { in: "0e292", out: "0", err: nil },
    AtofTest { in: "0e347", out: "0", err: nil }, AtofTest { in: "0e348", out: "0", err: nil },
    AtofTest { in: "-0e291", out: "-0", err: nil },
    AtofTest { in: "-0e292", out: "-0", err: nil },
    AtofTest { in: "-0e347", out: "-0", err: nil },
    AtofTest { in: "-0e348", out: "-0", err: nil },
    AtofTest { in: "0x0p126", out: "0", err: nil },
    AtofTest { in: "0x0p127", out: "0", err: nil },
    AtofTest { in: "0x0p128", out: "0", err: nil },
    AtofTest { in: "0x0p129", out: "0", err: nil },
    AtofTest { in: "0x0p130", out: "0", err: nil },
    AtofTest { in: "0x0p1022", out: "0", err: nil },
    AtofTest { in: "0x0p1023", out: "0", err: nil },
    AtofTest { in: "0x0p1024", out: "0", err: nil },
    AtofTest { in: "0x0p1025", out: "0", err: nil },
    AtofTest { in: "0x0p1026", out: "0", err: nil },
    AtofTest { in: "-0x0p126", out: "-0", err: nil },
    AtofTest { in: "-0x0p127", out: "-0", err: nil },
    AtofTest { in: "-0x0p128", out: "-0", err: nil },
    AtofTest { in: "-0x0p129", out: "-0", err: nil },
    AtofTest { in: "-0x0p130", out: "-0", err: nil },
    AtofTest { in: "-0x0p1022", out: "-0", err: nil },
    AtofTest { in: "-0x0p1023", out: "-0", err: nil },
    AtofTest { in: "-0x0p1024", out: "-0", err: nil },
    AtofTest { in: "-0x0p1025", out: "-0", err: nil },
    AtofTest { in: "-0x0p1026", out: "-0", err: nil },
    AtofTest { in: "nan", out: "NaN", err: nil }, AtofTest { in: "NaN", out: "NaN", err: nil },
    AtofTest { in: "NAN", out: "NaN", err: nil },
    AtofTest { in: "inf", out: "+Inf", err: nil },
    AtofTest { in: "-Inf", out: "-Inf", err: nil },
    AtofTest { in: "+INF", out: "+Inf", err: nil },
    AtofTest { in: "-Infinity", out: "-Inf", err: nil },
    AtofTest { in: "+INFINITY", out: "+Inf", err: nil },
    AtofTest { in: "Infinity", out: "+Inf", err: nil },
    AtofTest { in: "1.7976931348623157e308", out: "1.7976931348623157e+308", err: nil },
    AtofTest { in: "-1.7976931348623157e308", out: "-1.7976931348623157e+308", err: nil },
    AtofTest { in: "0x1.fffffffffffffp1023", out: "1.7976931348623157e+308", err: nil },
    AtofTest { in: "-0x1.fffffffffffffp1023", out: "-1.7976931348623157e+308", err: nil },
    AtofTest { in: "0x1fffffffffffffp+971", out: "1.7976931348623157e+308", err: nil },
    AtofTest { in: "-0x1fffffffffffffp+971", out: "-1.7976931348623157e+308", err: nil },
    AtofTest { in: "0x.1fffffffffffffp1027", out: "1.7976931348623157e+308", err: nil },
    AtofTest { in: "-0x.1fffffffffffffp1027", out: "-1.7976931348623157e+308", err: nil },
    AtofTest { in: "1.7976931348623159e308", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-1.7976931348623159e308", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "0x1p1024", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-0x1p1024", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "0x2p1023", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-0x2p1023", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "0x.1p1028", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-0x.1p1028", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "0x.2p1027", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-0x.2p1027", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "1.7976931348623158e308", out: "1.7976931348623157e+308", err: nil },
    AtofTest { in: "-1.7976931348623158e308", out: "-1.7976931348623157e+308", err: nil },
    AtofTest { in: "0x1.fffffffffffff7fffp1023", out: "1.7976931348623157e+308", err: nil },
    AtofTest { in: "-0x1.fffffffffffff7fffp1023", out: "-1.7976931348623157e+308", err: nil },
    AtofTest { in: "1.797693134862315808e308", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-1.797693134862315808e308", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "0x1.fffffffffffff8p1023", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-0x1.fffffffffffff8p1023", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "0x1fffffffffffff.8p+971", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-0x1fffffffffffff8p+967", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "0x.1fffffffffffff8p1027", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-0x.1fffffffffffff9p1027", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "1e308", out: "1e+308", err: nil },
    AtofTest { in: "2e308", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "1e309", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "0x1p1025", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "1e310", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-1e310", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "1e400", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-1e400", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "1e400000", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-1e400000", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "0x1p1030", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "0x1p2000", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "0x1p2000000000", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-0x1p1030", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "-0x1p2000", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "-0x1p2000000000", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "1e-305", out: "1e-305", err: nil },
    AtofTest { in: "1e-306", out: "1e-306", err: nil },
    AtofTest { in: "1e-307", out: "1e-307", err: nil },
    AtofTest { in: "1e-308", out: "1e-308", err: nil },
    AtofTest { in: "1e-309", out: "1e-309", err: nil },
    AtofTest { in: "1e-310", out: "1e-310", err: nil },
    AtofTest { in: "1e-322", out: "1e-322", err: nil },
    AtofTest { in: "5e-324", out: "5e-324", err: nil },
    AtofTest { in: "4e-324", out: "5e-324", err: nil },
    AtofTest { in: "3e-324", out: "5e-324", err: nil },
    AtofTest { in: "2e-324", out: "0", err: nil },
    AtofTest { in: "1e-350", out: "0", err: nil },
    AtofTest { in: "1e-400000", out: "0", err: nil },
    AtofTest { in: "1e-345", out: "0", err: nil },
    AtofTest { in: "1e-343", out: "0", err: nil },
    AtofTest { in: "9.999999999999999999e-343", out: "0", err: nil },
    AtofTest { in: "0x2.00000000000000p-1010", out: "1.8227805048890994e-304", err: nil },
    AtofTest { in: "0x1.fffffffffffff0p-1010", out: "1.8227805048890992e-304", err: nil },
    AtofTest { in: "0x1.fffffffffffff7p-1010", out: "1.8227805048890992e-304", err: nil },
    AtofTest { in: "0x1.fffffffffffff8p-1010", out: "1.8227805048890994e-304", err: nil },
    AtofTest { in: "0x1.fffffffffffff9p-1010", out: "1.8227805048890994e-304", err: nil },
    AtofTest { in: "0x2.00000000000000p-1022", out: "4.450147717014403e-308", err: nil },
    AtofTest { in: "0x1.fffffffffffff0p-1022", out: "4.4501477170144023e-308", err: nil },
    AtofTest { in: "0x1.fffffffffffff7p-1022", out: "4.4501477170144023e-308", err: nil },
    AtofTest { in: "0x1.fffffffffffff8p-1022", out: "4.450147717014403e-308", err: nil },
    AtofTest { in: "0x1.fffffffffffff9p-1022", out: "4.450147717014403e-308", err: nil },
    AtofTest { in: "0x1.00000000000000p-1022", out: "2.2250738585072014e-308", err: nil },
    AtofTest { in: "0x0.fffffffffffff0p-1022", out: "2.225073858507201e-308", err: nil },
    AtofTest { in: "0x0.ffffffffffffe0p-1022", out: "2.2250738585072004e-308", err: nil },
    AtofTest { in: "0x0.ffffffffffffe7p-1022", out: "2.2250738585072004e-308", err: nil },
    AtofTest { in: "0x1.ffffffffffffe8p-1023", out: "2.225073858507201e-308", err: nil },
    AtofTest { in: "0x1.ffffffffffffe9p-1023", out: "2.225073858507201e-308", err: nil },
    AtofTest { in: "0x0.00000003fffff0p-1022", out: "2.072261e-317", err: nil },
    AtofTest { in: "0x0.00000003456780p-1022", out: "1.694649e-317", err: nil },
    AtofTest { in: "0x0.00000003456787p-1022", out: "1.694649e-317", err: nil },
    AtofTest { in: "0x0.00000003456788p-1022", out: "1.694649e-317", err: nil },
    AtofTest { in: "0x0.00000003456790p-1022", out: "1.6946496e-317", err: nil },
    AtofTest { in: "0x0.00000003456789p-1022", out: "1.6946496e-317", err: nil },
    AtofTest { in: "0x0.0000000345678800000000000000000000000001p-1022", out: "1.6946496e-317", err: nil },
    AtofTest { in: "0x0.000000000000f0p-1022", out: "7.4e-323", err: nil },
    AtofTest { in: "0x0.00000000000060p-1022", out: "3e-323", err: nil },
    AtofTest { in: "0x0.00000000000058p-1022", out: "3e-323", err: nil },
    AtofTest { in: "0x0.00000000000057p-1022", out: "2.5e-323", err: nil },
    AtofTest { in: "0x0.00000000000050p-1022", out: "2.5e-323", err: nil },
    AtofTest { in: "0x0.00000000000010p-1022", out: "5e-324", err: nil },
    AtofTest { in: "0x0.000000000000081p-1022", out: "5e-324", err: nil },
    AtofTest { in: "0x0.00000000000008p-1022", out: "0", err: nil },
    AtofTest { in: "0x0.00000000000007fp-1022", out: "0", err: nil },
    AtofTest { in: "1e-4294967296", out: "0", err: nil },
    AtofTest { in: "1e+4294967296", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "1e-18446744073709551616", out: "0", err: nil },
    AtofTest { in: "1e+18446744073709551616", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "0x1p-4294967296", out: "0", err: nil },
    AtofTest { in: "0x1p+4294967296", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "0x1p-18446744073709551616", out: "0", err: nil },
    AtofTest { in: "0x1p+18446744073709551616", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "1e", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "1e-", out: "0", err: ERR_SYNTAX },
    AtofTest { in: ".e-1", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "1\x00.2", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x.", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x1", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x.1", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x1p", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x.1p", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x1p+", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x.1p+", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x1p-", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x.1p-", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x1p+2", out: "4", err: nil },
    AtofTest { in: "0x.1p+2", out: "0.25", err: nil },
    AtofTest { in: "0x1p-2", out: "0.25", err: nil },
    AtofTest { in: "0x.1p-2", out: "0.015625", err: nil },
    AtofTest { in: "2.2250738585072012e-308", out: "2.2250738585072014e-308", err: nil },
    AtofTest { in: "2.2250738585072011e-308", out: "2.225073858507201e-308", err: nil },
    AtofTest { in: "4.630813248087435e+307", out: "4.630813248087435e+307", err: nil },
    AtofTest { in: "22.222222222222222", out: "22.22222222222222", err: nil },
    AtofTest { in: "2." + strings::repeat("2", 4000) + "e+1", out: "22.22222222222222", err: nil },
    AtofTest { in: "0x1.1111111111111p222", out: "7.18931911124017e+66", err: nil },
    AtofTest { in: "0x2.2222222222222p221", out: "7.18931911124017e+66", err: nil },
    AtofTest { in: "0x2." + strings::repeat("2", 4000) + "p221", out: "7.18931911124017e+66", err: nil },
    AtofTest { in: "1.00000000000000011102230246251565404236316680908203125", out: "1", err: nil },
    AtofTest { in: "0x1.00000000000008p0", out: "1", err: nil },
    AtofTest { in: "1.00000000000000011102230246251565404236316680908203124", out: "1", err: nil },
    AtofTest { in: "0x1.00000000000007Fp0", out: "1", err: nil },
    AtofTest { in: "1.00000000000000011102230246251565404236316680908203126", out: "1.0000000000000002", err: nil },
    AtofTest { in: "0x1.000000000000081p0", out: "1.0000000000000002", err: nil },
    AtofTest { in: "0x1.00000000000009p0", out: "1.0000000000000002", err: nil },
    AtofTest { in: "1.00000000000000011102230246251565404236316680908203125" + strings::repeat("0", 10000) + "1", out: "1.0000000000000002", err: nil },
    AtofTest { in: "0x1.00000000000008" + strings::repeat("0", 10000) + "1p0", out: "1.0000000000000002", err: nil },
    AtofTest { in: "1.00000000000000033306690738754696212708950042724609375", out: "1.0000000000000004", err: nil },
    AtofTest { in: "0x1.00000000000018p0", out: "1.0000000000000004", err: nil },
    AtofTest { in: "1090544144181609348671888949248", out: "1.0905441441816093e+30", err: nil },
    AtofTest { in: "1090544144181609348835077142190", out: "1.0905441441816094e+30", err: nil },
    AtofTest { in: "1_23.50_0_0e+1_2", out: "1.235e+14", err: nil },
    AtofTest { in: "-_123.5e+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "+_123.5e+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "_123.5e+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "1__23.5e+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "123_.5e+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "123._5e+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "123.5_e+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "123.5__0e+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "123.5e_+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "123.5e+_12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "123.5e_-12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "123.5e-_12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "123.5e+1__2", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "123.5e+12_", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x_1_2.3_4_5p+1_2", out: "74565", err: nil },
    AtofTest { in: "-_0x12.345p+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "+_0x12.345p+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "_0x12.345p+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x__12.345p+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x1__2.345p+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x12_.345p+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x12._345p+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x12.3__45p+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x12.345_p+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x12.345p_+12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x12.345p+_12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x12.345p_-12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x12.345p-_12", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x12.345p+1__2", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "0x12.345p+12_", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "1e100x", out: "0", err: ERR_SYNTAX },
    AtofTest { in: "1e1000x", out: "0", err: ERR_SYNTAX }
]

let atof32tests: [AtofTest] = [
    AtofTest { in: "0x1p-100", out: "7.888609e-31", err: nil },
    AtofTest { in: "0x1p100", out: "1.2676506e+30", err: nil },
    AtofTest { in: "1.000000059604644775390625", out: "1", err: nil },
    AtofTest { in: "0x1.000001p0", out: "1", err: nil },
    AtofTest { in: "1.000000059604644775390624", out: "1", err: nil },
    AtofTest { in: "0x1.0000008p0", out: "1", err: nil },
    AtofTest { in: "0x1.000000fp0", out: "1", err: nil },
    AtofTest { in: "1.000000059604644775390626", out: "1.0000001", err: nil },
    AtofTest { in: "0x1.000002p0", out: "1.0000001", err: nil },
    AtofTest { in: "0x1.0000018p0", out: "1.0000001", err: nil },
    AtofTest { in: "0x1.0000011p0", out: "1.0000001", err: nil },
    AtofTest { in: "1.000000059604644775390625" + strings::repeat("0", 10000) + "1", out: "1.0000001", err: nil },
    AtofTest { in: "0x1.000001" + strings::repeat("0", 10000) + "1p0", out: "1.0000001", err: nil },
    AtofTest { in: "340282346638528859811704183484516925440", out: "3.4028235e+38", err: nil },
    AtofTest { in: "-340282346638528859811704183484516925440", out: "-3.4028235e+38", err: nil },
    AtofTest { in: "0x.ffffffp128", out: "3.4028235e+38", err: nil },
    AtofTest { in: "-340282346638528859811704183484516925440", out: "-3.4028235e+38", err: nil },
    AtofTest { in: "-0x.ffffffp128", out: "-3.4028235e+38", err: nil },
    AtofTest { in: "3.4028236e38", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-3.4028236e38", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "0x1.0p128", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-0x1.0p128", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "3.402823567e38", out: "3.4028235e+38", err: nil },
    AtofTest { in: "-3.402823567e38", out: "-3.4028235e+38", err: nil },
    AtofTest { in: "0x.ffffff7fp128", out: "3.4028235e+38", err: nil },
    AtofTest { in: "-0x.ffffff7fp128", out: "-3.4028235e+38", err: nil },
    AtofTest { in: "3.4028235678e38", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-3.4028235678e38", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "0x.ffffff8p128", out: "+Inf", err: ERR_RANGE },
    AtofTest { in: "-0x.ffffff8p128", out: "-Inf", err: ERR_RANGE },
    AtofTest { in: "1e-38", out: "1e-38", err: nil },
    AtofTest { in: "1e-39", out: "1e-39", err: nil },
    AtofTest { in: "1e-40", out: "1e-40", err: nil },
    AtofTest { in: "1e-41", out: "1e-41", err: nil },
    AtofTest { in: "1e-42", out: "1e-42", err: nil },
    AtofTest { in: "1e-43", out: "1e-43", err: nil },
    AtofTest { in: "1e-44", out: "1e-44", err: nil },
    AtofTest { in: "6e-45", out: "6e-45", err: nil },
    AtofTest { in: "5e-45", out: "6e-45", err: nil },
    AtofTest { in: "1e-45", out: "1e-45", err: nil },
    AtofTest { in: "2e-45", out: "1e-45", err: nil },
    AtofTest { in: "3e-45", out: "3e-45", err: nil },
    AtofTest { in: "0x0.89aBcDp-125", out: "1.2643093e-38", err: nil },
    AtofTest { in: "0x0.8000000p-125", out: "1.1754944e-38", err: nil },
    AtofTest { in: "0x0.1234560p-125", out: "1.671814e-39", err: nil },
    AtofTest { in: "0x0.1234567p-125", out: "1.671814e-39", err: nil },
    AtofTest { in: "0x0.1234568p-125", out: "1.671814e-39", err: nil },
    AtofTest { in: "0x0.1234569p-125", out: "1.671815e-39", err: nil },
    AtofTest { in: "0x0.1234570p-125", out: "1.671815e-39", err: nil },
    AtofTest { in: "0x0.0000010p-125", out: "1e-45", err: nil },
    AtofTest { in: "0x0.00000081p-125", out: "1e-45", err: nil },
    AtofTest { in: "0x0.0000008p-125", out: "0", err: nil },
    AtofTest { in: "0x0.0000007p-125", out: "0", err: nil },
    AtofTest { in: "1e-70", out: "0", err: nil }, AtofTest { in: "1e-65", out: "0", err: nil },
    AtofTest { in: "1e-64", out: "0", err: nil },
    AtofTest { in: "9.999999999999999999e-64", out: "0", err: nil },
    AtofTest { in: "4951760157141521099596496896", out: "4.9517602e+27", err: nil }
]

struct AtofSimpleTest {
    x: float,
    s: string,
}

let mutable atof_once = sync::Once {}

let mutable atof_random_tests: [AtofSimpleTest] = nil

let mutable benchmarks_random_bits: [string; 1024] = ([string; 1024])::zero()

let mutable benchmarks_random_normal: [string; 1024] = ([string; 1024])::zero()

function init_atof() {
    atof_once.do(init_atof_once)
}

function init_atof_once() {
    if testing::short() {
        atof_random_tests = ([AtofSimpleTest])::with_length(100)
    } else {
        atof_random_tests = ([AtofSimpleTest])::with_length(10000)
    }
    for i in 0..<atof_random_tests.length() {
        let n = ((rand::uint32() as uint64) << 32) | (rand::uint32() as uint64)
        let x = math::float64frombits(n)
        let s = format_float(x, 'g', -1, 64)
        atof_random_tests[i] = AtofSimpleTest { x: x, s: s }
    }
    for i in 0..<benchmarks_random_bits.length() {
        let bits = ((rand::uint32() as uint64) << 32) | (rand::uint32() as uint64)
        let x = math::float64frombits(bits)
        benchmarks_random_bits[i] = format_float(x, 'g', -1, 64)
    }
    for i in 0..<benchmarks_random_normal.length() {
        let x = rand::norm_float64()
        benchmarks_random_normal[i] = format_float(x, 'g', -1, 64)
    }
}

export function test_parse_float_prefix(mutable t: &testing::T) {
    for i in 0..<atoftests.length() {
        let test = &atoftests[i]
        if test.err != nil {
            continue
        }
        for suffix in [" ", "q", "+", "-", "<", "=", ">", "(", ")", "i", "init"] {
            let in = test.in + suffix
            let (_, n, err) = parse_float_prefix(in, 64)
            if err != nil {
                t.common.errorf("ParseFloatPrefix(%q, 64): err = %v; want no error", in, err)
            }
            if n != test.in.length() {
                t.common.errorf("ParseFloatPrefix(%q, 64): n = %d; want %d", in, n, test.in.length())
            }
        }
    }
}

function test_atof_inner(mutable t: &testing::T, opt: boolean) {
    init_atof()
    let oldopt = set_optimize(opt)
    {
        let mutable i = 0
        while i < atoftests.length() {
            let test = &atoftests[i]
            let (out, err) = parse_float(test.in, 64)
            let outs = format_float(out, 'g', -1, 64)
            if outs != test.out or not reflect::deep_equal(err, test.err) {
                t.common.errorf("ParseFloat(%v, 64) = %v, %v want %v, %v", test.in, out, err, test.out, test.err)
            }
            if out as float32 as float == out {
                let (out, err) = parse_float(test.in, 32)
                let out32 = out as float32
                if out32 as float != out {
                    t.common.errorf("ParseFloat(%v, 32) = %v, not a float32 (closest is %v)", test.in, out, out32 as float)
                    i += 1
                    continue
                }
                let outs = format_float(out32 as float, 'g', -1, 32)
                if outs != test.out or not reflect::deep_equal(err, test.err) {
                    t.common.errorf("ParseFloat(%v, 32) = %v, %v want %v, %v  # %v", test.in, out32, err, test.out, test.err, out)
                }
            }
            i += 1
        }
    }
    for test in atof32tests {
        let (out, err) = parse_float(test.in, 32)
        let out32 = out as float32
        if out32 as float != out {
            t.common.errorf("ParseFloat(%v, 32) = %v, not a float32 (closest is %v)", test.in, out, out32 as float)
            continue
        }
        let outs = format_float(out32 as float, 'g', -1, 32)
        if outs != test.out or not reflect::deep_equal(err, test.err) {
            t.common.errorf("ParseFloat(%v, 32) = %v, %v want %v, %v  # %v", test.in, out32, err, test.out, test.err, out)
        }
    }
    set_optimize(oldopt)
}

export function test_atof(t: &testing::T) {
    test_atof_inner(t, true)
}

export function test_atof_slow(t: &testing::T) {
    test_atof_inner(t, false)
}

export function test_atof_random(mutable t: &testing::T) {
    init_atof()
    for test in atof_random_tests {
        let (x, _) = parse_float(test.s, 64)
        when {
            x == test.x => {
            }
            math::is_nan(test.x) and math::is_nan(x) => {
            }
            _ => {
                t.common.errorf("number %s badly parsed as %b (expected %b)", test.s, x, test.x)
            }
        }
    }
    t.common.logf("tested %d random numbers", atof_random_tests.length())
}

let round_trip_cases: [struct { f: float, s: string }] = [struct { f: float, s: string } { f: 8865794286000691 << 39, s: "4.87402195346389e+27" }, struct { f: float, s: string } { f: 8865794286000692 << 39, s: "4.8740219534638903e+27" }]

export function test_round_trip(mutable t: &testing::T) {
    for tt in round_trip_cases {
        let old = set_optimize(false)
        let mutable s = format_float(tt.f, 'g', -1, 64)
        if s != tt.s {
            t.common.errorf("no-opt FormatFloat(%b) = %s, want %s", tt.f, s, tt.s)
        }
        let (mutable f, mutable err) = parse_float(tt.s, 64)
        if f != tt.f or err != nil {
            t.common.errorf("no-opt ParseFloat(%s) = %b, %v want %b, nil", tt.s, f, err, tt.f)
        }
        set_optimize(true)
        s = format_float(tt.f, 'g', -1, 64)
        if s != tt.s {
            t.common.errorf("opt FormatFloat(%b) = %s, want %s", tt.f, s, tt.s)
        }
        (f, err) = parse_float(tt.s, 64)
        if f != tt.f or err != nil {
            t.common.errorf("opt ParseFloat(%s) = %b, %v want %b, nil", tt.s, f, err, tt.f)
        }
        set_optimize(old)
    }
}

// test_round_trip32 tries a fraction of all finite positive float32 values.
export function test_round_trip32(mutable t: &testing::T) {
    let mutable step = 997 as uint32
    if testing::short() {
        step = 99991
    }
    let mutable count = 0
    {
        let mutable i = 0 as uint32
        while i < 0xff << 23 {
            let mutable f = math::float32frombits(i)
            if i & 1 == 1 {
                f = -f
            }
            let s = format_float(f as float, 'g', -1, 32)
            let (parsed, err) = parse_float(s, 32)
            let parsed32 = parsed as float32
            when {
                err != nil => {
                    t.common.errorf("ParseFloat(%q, 32) gave error %s", s, err)
                }
                parsed32 as float != parsed => {
                    t.common.errorf("ParseFloat(%q, 32) = %v, not a float32 (nearest is %v)", s, parsed, parsed32)
                }
                parsed32 != f => {
                    t.common.errorf("ParseFloat(%q, 32) = %b (expected %b)", s, parsed32, f)
                }
            }
            count += 1
            i += step
        }
    }
    t.common.logf("tested %d float32's", count)
}

// Issue 42297: a lot of code in the wild accidentally calls ParseFloat(s, 10)
// or ParseFloat(s, 0), so allow bitSize values other than 32 and 64.
export function test_parse_float_incorrect_bit_size(mutable t: &testing::T) {
    const S = "1.5e308"
    const WANT = 1.5e308
    for bit_size in [0, 10, 100, 128] {
        let (f, err) = parse_float(S, bit_size)
        if err != nil {
            t.common.fatalf("ParseFloat(%q, %d) gave error %s", S, bit_size, err)
        }
        if f != WANT {
            t.common.fatalf("ParseFloat(%q, %d) = %g (expected %g)", S, bit_size, f, WANT)
        }
    }
}

export function benchmark_atof64_decimal(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            parse_float("33909", 64)
            i += 1
        }
    }
}

export function benchmark_atof64_float(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            parse_float("339.7784", 64)
            i += 1
        }
    }
}

export function benchmark_atof64_float_exp(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            parse_float("-5.09e75", 64)
            i += 1
        }
    }
}

export function benchmark_atof64_big(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            parse_float("123456789123456789123456789", 64)
            i += 1
        }
    }
}

export function benchmark_atof64_random_bits(mutable b: &testing::B) {
    init_atof()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            parse_float(benchmarks_random_bits[i % 1024], 64)
            i += 1
        }
    }
}

export function benchmark_atof64_random_floats(mutable b: &testing::B) {
    init_atof()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            parse_float(benchmarks_random_normal[i % 1024], 64)
            i += 1
        }
    }
}

export function benchmark_atof64_random_long_floats(mutable b: &testing::B) {
    init_atof()
    let mutable samples = ([string])::with_length(atof_random_tests.length())
    for (i, t) in atof_random_tests {
        samples[i] = format_float(t.x, 'g', 20, 64)
    }
    b.reset_timer()
    let mutable idx = 0
    {
        let mutable i = 0
        while i < b.n {
            parse_float(samples[idx], 64)
            idx += 1
            if idx == samples.length() {
                idx = 0
            }
            i += 1
        }
    }
}

export function benchmark_atof32_decimal(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            parse_float("33909", 32)
            i += 1
        }
    }
}

export function benchmark_atof32_float(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            parse_float("339.778", 32)
            i += 1
        }
    }
}

export function benchmark_atof32_float_exp(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            parse_float("12.3456e32", 32)
            i += 1
        }
    }
}

export function benchmark_atof32_random(mutable b: &testing::B) {
    let mutable n = 997 as uint32
    let mutable float32strings: [string; 4096] = ([string; 4096])::zero()
    for i in 0..<float32strings.length() {
        n = (99991 * n + 42) % (0xff << 23)
        float32strings[i] = format_float(math::float32frombits(n) as float, 'g', -1, 32)
    }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            parse_float(float32strings[i % 4096], 32)
            i += 1
        }
    }
}

export function benchmark_atof32_random_long(mutable b: &testing::B) {
    let mutable n = 997 as uint32
    let mutable float32strings: [string; 4096] = ([string; 4096])::zero()
    for i in 0..<float32strings.length() {
        n = (99991 * n + 42) % (0xff << 23)
        float32strings[i] = format_float(math::float32frombits(n) as float, 'g', 20, 32)
    }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            parse_float(float32strings[i % 4096], 32)
            i += 1
        }
    }
}
