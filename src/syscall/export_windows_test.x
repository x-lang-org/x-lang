// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/export_windows_test.go
module syscall

import unsafe as _

//go:linkname new_proc_thread_attribute_list syscall.NewProcThreadAttributeList
export let new_proc_thread_attribute_list = new_proc_thread_attribute_list_inner

//go:linkname update_proc_thread_attribute syscall.UpdateProcThreadAttribute
export let update_proc_thread_attribute = update_proc_thread_attribute_inner

//go:linkname delete_proc_thread_attribute_list syscall.DeleteProcThreadAttributeList
export let delete_proc_thread_attribute_list = delete_proc_thread_attribute_list_inner

export const PROC_THREAD_ATTRIBUTE_HANDLE_LIST = PROC_THREAD_ATTRIBUTE_HANDLE_LIST_inner

//go:linkname encode_wtf16 syscall.EncodeWTF16
export let encode_wtf16 = encode_wtf16_inner

//go:linkname decode_wtf16 syscall.DecodeWTF16
export let decode_wtf16 = decode_wtf16_inner

//go:linkname env_sorted syscall.EnvSorted
export let env_sorted = env_sorted_inner
