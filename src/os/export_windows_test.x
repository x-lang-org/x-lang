// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/export_windows_test.go
module os

export let add_extended_prefix = add_extended_prefix_inner

export let new_console_file = new_console_file_inner

export let command_line_to_argv = command_line_to_argv_inner

export let allow_read_dir_file_id = &allow_read_dir_file_id_inner

export let split_path = split_path_inner
