// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !aix && !darwin && !dragonfly && !freebsd && !js && !netbsd && !openbsd && !solaris && !wasip1

// Translated from go1.27.5 src/os/sticky_notbsd.go
module os

const SUPPORTS_CREATE_WITH_STICKY_BIT = true
