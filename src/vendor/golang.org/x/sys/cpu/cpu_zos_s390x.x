// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/cpu_zos_s390x.go
module cpu

import unsafe as _

//go:linkname init_s390_xbase golang.org/x/sys/cpu.initS390Xbase
function init_s390_xbase() {
    let facilities = stfle()
    s390_x.has_zarch = facilities.has(zarch)
    s390_x.has_stfle = facilities.has(stflef)
    s390_x.has_ldisp = facilities.has(ldisp)
    s390_x.has_eimm = facilities.has(eimm)
    s390_x.has_etf3_eh = facilities.has(etf3eh)
    s390_x.has_dfp = facilities.has(dfp)
    s390_x.has_msa = facilities.has(msa)
    s390_x.has_vx = facilities.has(vx)
    if s390_x.has_vx {
        s390_x.has_vxe = facilities.has(vxe)
    }
}
