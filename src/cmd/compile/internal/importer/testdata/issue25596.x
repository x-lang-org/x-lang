// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module issue25596

export interface E {
    function m() -> T
}

export interface T extends E {}
