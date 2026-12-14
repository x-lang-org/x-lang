// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/linkname.go
module runtime

import unsafe as _

//go:linkname write runtime.write
//go:linkname cgo_panic_internal runtime._cgo_panic_internal
//go:linkname cgo_always_false runtime.cgoAlwaysFalse
//go:linkname cgo_use runtime.cgoUse
//go:linkname cgo_keep_alive runtime.cgoKeepAlive
//go:linkname cgo_check_pointer runtime.cgoCheckPointer
//go:linkname cgo_check_result runtime.cgoCheckResult
//go:linkname cgo_no_callback runtime.cgoNoCallback
//go:linkname gobytes runtime.gobytes
//go:linkname gostringn runtime.gostringn
//go:linkname do_init runtime.doInit
//go:linkname overflow_error runtime.overflowError
//go:linkname divide_error runtime.divideError
//go:linkname extra_m_in_use runtime.extraMInUse
//go:linkname blockevent runtime.blockevent
//go:linkname have_high_res_sleep runtime.haveHighResSleep
//go:linkname block_until_empty_finalizer_queue runtime.blockUntilEmptyFinalizerQueue
//go:linkname locked_os_thread runtime.lockedOSThread
