// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file is used as input to cgo --godefs (GOOS=arm64 or amd64) to
// generate the types used in viminfo_darwin_{arm64,amd64}.go which are
// hand edited as appropriate, primarily to avoid exporting the types.
//go:build ignore

// Translated from go1.27.5 src/runtime/pprof/defs_darwin.go
module pprof

import "C" as c

type MachVMRegionBasicInfoData = c::Vm_region_basic_info_data_64_t

const VM_PROT_READ = c::vm_prot_read

const VM_PROT_WRITE = c::vm_prot_write

const VM_PROT_EXECUTE = c::vm_prot_execute

const MACH_SEND_INVALID_DEST = c::mach_send_invalid_dest

const MAXPATHLEN = c::maxpathlen
