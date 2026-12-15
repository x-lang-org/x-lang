// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/linkname.x
module runtime

import unsafe as _

//x:linkname write_inner runtime.write
//x:linkname cgo_panic_internal runtime._cgo_panic_internal
//x:linkname cgo_always_false runtime.cgoAlwaysFalse
//x:linkname cgo_use runtime.cgoUse
//x:linkname cgo_keep_alive runtime.cgoKeepAlive
//x:linkname cgo_check_pointer_inner runtime.cgoCheckPointer
//x:linkname cgo_check_result runtime.cgoCheckResult
//x:linkname cgo_no_callback runtime.cgoNoCallback
//x:linkname gobytes runtime.gobytes
//x:linkname gostringn runtime.gostringn
//x:linkname do_init runtime.doInit
//x:linkname overflow_error runtime.overflowError
//x:linkname divide_error runtime.divideError
//x:linkname extra_m_in_use runtime.extraMInUse
//x:linkname blockevent runtime.blockevent
//x:linkname have_high_res_sleep runtime.haveHighResSleep
//x:linkname block_until_empty_finalizer_queue_inner runtime.blockUntilEmptyFinalizerQueue
//x:linkname locked_os_thread_inner runtime.lockedOSThread
