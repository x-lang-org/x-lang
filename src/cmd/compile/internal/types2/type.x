// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/type.go
module types2

import cmd.compile.internal.syntax

// A Type represents a type of Go.
// All types implement the Type interface.
export alias Type = syntax::Type
