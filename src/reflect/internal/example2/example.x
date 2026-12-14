// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/reflect/internal/example2/example.go
module example2

export struct MyStruct {
    export my_structs: [MyStruct],
    export my_struct: &MyStruct,
}
