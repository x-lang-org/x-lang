// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module stdio

import "C" as c

export let stdout = (C::get_stdout() as (&File))

export let stderr = (C::get_stderr() as (&File))
