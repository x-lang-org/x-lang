// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build fips140v1.26

// X 0.0.3 — src/crypto/internal/fips140test/acvp_fips140v1.26_test.x
module fipstest

import embed as _

//x:embed acvp_capabilities_fips140v1.26.json
let mutable capabilities_json: [byte]

let test_config_file = "acvp_test_fips140v1.26.config.json"
