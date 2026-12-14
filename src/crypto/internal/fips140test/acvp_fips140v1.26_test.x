// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build fips140v1.26

// Translated from go1.27.5 src/crypto/internal/fips140test/acvp_fips140v1.26_test.go
module fipstest

import embed as _

//go:embed acvp_capabilities_fips140v1.26.json
let mutable capabilities_json: [byte] = nil

let test_config_file = "acvp_test_fips140v1.26.config.json"
