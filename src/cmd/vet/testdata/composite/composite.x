// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file contains the test for untagged struct literals.

module composite

import flag

let good_struct_literal = flag::Flag { name: "Name", usage: "Usage" }

let bad_struct_literal = flag::Flag { name: "Name", usage: "Usage", value: nil, def_value: "DefValue" }
