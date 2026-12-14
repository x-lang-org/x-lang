// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/export_windows_test.go
module syscall

export let new_proc_thread_attribute_list = new_proc_thread_attribute_list_inner

export let update_proc_thread_attribute = update_proc_thread_attribute_inner

export let delete_proc_thread_attribute_list = delete_proc_thread_attribute_list_inner

export const PROC_THREAD_ATTRIBUTE_HANDLE_LIST = PROC_THREAD_ATTRIBUTE_HANDLE_LIST_inner

export let encode_wtf16 = encode_wtf16_inner

export let decode_wtf16 = decode_wtf16_inner

export let env_sorted = env_sorted_inner
