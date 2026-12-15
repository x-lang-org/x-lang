// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/cpu/cpu_windows.x
module cpu

import unsafe as _

const PF_ARM_V8_CRYPTO_INSTRUCTIONS_AVAILABLE = 30

const PF_ARM_V8_CRC32_INSTRUCTIONS_AVAILABLE = 31

const PF_ARM_V81_ATOMIC_INSTRUCTIONS_AVAILABLE = 34

const PF_ARM_SHA3_INSTRUCTIONS_AVAILABLE = 64

const PF_ARM_SHA512_INSTRUCTIONS_AVAILABLE = 65

// is_processor_feature_present calls windows IsProcessorFeaturePresent API.
//x:linknamestd is_processor_feature_present internal/cpu.isProcessorFeaturePresent
extern function is_processor_feature_present(processor_feature: uint32) -> boolean
