// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !math_big_pure_go

// Translated from go1.27.5 src/math/big/arithvec_s390x.go
module big

import internal.cpu

let has_vx = cpu::s390_x.has_vx

extern function add_v_vvec(z: [Word], x: [Word], y: [Word]) -> Word

extern function sub_v_vvec(z: [Word], x: [Word], y: [Word]) -> Word
