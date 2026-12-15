// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/types2/type.x
module types2

import cmd.compile.internal.syntax

// A Type represents a type of Go.
// All types implement the Type interface.
export alias Type = syntax::Type
