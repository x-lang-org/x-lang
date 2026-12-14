// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/flag/export_test.go
module flag

import io
import os

export let default_usage = usage

// reset_for_testing clears all flag state and sets the usage function as directed.
// After calling ResetForTesting, parse errors in flag handling will not
// exit the program.
export function reset_for_testing(usage_1: () -> unit) {
    command_line = new_flag_set(os::args[0], CONTINUE_ON_ERROR)
    command_line.set_output(io::discard)
    command_line.usage = command_line_usage
    usage = usage_1
}
