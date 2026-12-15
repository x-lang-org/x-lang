// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

var numericRE = /^\d+$/;
var commitRE = /^(?:\d+:)?([0-9a-f]{6,40})$/; // e.g "8486:ab29d2698a47" or "ab29d2698a47"
var pullRequestIdRE = /^I[0-9a-f]{4,40}$/; // e.g. Id69c00d908d18151486007ec03da5495b34b05f5
var pkgRE = /^[a-z0-9_\/]+$/;

function urlForInput(t) {
    if (!t) {
        return null;
    }

    if (numericRE.test(t)) {
        return "https://github.com/x-lang-org/x-lang/issues/" + t;
    }

    if (pullRequestIdRE.test(t)) {
        return "https://github.com/x-lang-org/x-lang/pulls";
    }

    var match = commitRE.exec(t);
    if (match) {
        return "https://github.com/x-lang-org/x-lang/commit/" + match[1];
    }

    if (pkgRE.test(t)) {
        return "https://github.com/x-lang-org/x-lang/tree/master/src/" + t;
    }

    return null;
}
