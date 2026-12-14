// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modfetch/coderepo_test.go
module modfetch

import archive.zip
import context
import crypto.sha256
import encoding.hex
import flag
import hash
import internal.testenv
import io
import log
import os
import path.filepath
import reflect
import strings
import testing
import time
import cmd.go.internal.cfg
import cmd.go.internal.modfetch.codehost
import cmd.go.internal.vcweb.vcstest
import "golang.org/x/mod/sumdb/dirhash"

export function test_main(m: &testing::M) {
    flag::parse()
    {
        let err = test_main_inner(m)
        if err != nil {
            log::fatal(err)
        }
    }
}

function test_main_inner(mutable m: &testing::M) -> Error {
    let mutable err: Error = nil
    cfg::goproxy = "direct"
    cfg::gosumdb = "off"
    let mutable dir: string = ""
    (dir, err) = os::mkdir_temp("", "gitrepo-test-")
    if err != nil {
        return err
    }
    defer function() {
        {
            let rm_err = os::remove_all(dir)
            if err == nil {
                err = rm_err
            }
        }
    }()
    cfg::gomodcache = filepath::join(dir, "modcache")
    {
        let err = os::mkdir(cfg::gomodcache, 0o755)
        if err != nil {
            return err
        }
    }
    cfg::sumdb_dir = filepath::join(dir, "sumdb")
    let mutable srv: &vcstest::Server = nil
    (srv, err) = vcstest::new_server()
    if err != nil {
        return err
    }
    defer function() {
        {
            let close_err = srv.close()
            if err == nil {
                err = close_err
            }
        }
    }()
    m.run()
    return nil
}

const VGOTEST1GIT = "github.com/rsc/vgotest1"

const VGOTEST1HG = "vcs-test.golang.org/hg/vgotest1.hg"

let alt_vgotests = { "hg": VGOTEST1HG }

struct CodeRepoTest {
    vcs: string,
    path: string,
    mpath: string,
    rev: string,
    err: string,
    version: string,
    name: string,
    short: string,
    time: time::Time,
    gomod: string,
    gomod_err: string,
    zip: [string],
    zip_err: string,
    zip_sum: string,
    zip_file_hash: string,
}

let code_repo_tests: [CodeRepoTest] = [CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1",
    rev: "v0.0.0",
    version: "v0.0.0",
    name: "80d85c5d4d17598a0e9055e7c175a32b415d6128",
    short: "80d85c5d4d17",
    time: time::date(2018, 2, 19, 23, 10, 6, 0, time::utc),
    zip: ["LICENSE", "README.md", "pkg/p.go"],
    zip_sum: "h1:zVEjciLdlk/TPWCOyZo7k24T+tOKRQC+u8MKq/xS80I=",
    zip_file_hash: "f2a1cc87156efcb18e6b2822aba5173da336bf0e9b6b627b764a93a950240e50",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1",
    rev: "v0.0.0-20180219231006-80d85c5d4d17",
    version: "v0.0.0-20180219231006-80d85c5d4d17",
    name: "80d85c5d4d17598a0e9055e7c175a32b415d6128",
    short: "80d85c5d4d17",
    time: time::date(2018, 2, 19, 23, 10, 6, 0, time::utc),
    zip: ["LICENSE", "README.md", "pkg/p.go"],
    zip_sum: "h1:nOznk2xKsLGkTnXe0q9t1Ewt9jxK+oadtafSUqHM3Ec=",
    zip_file_hash: "aba60ce70cfc0bb8d58d717f2cfdce227725bc574549b10120b24541c780a8e8",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1",
    rev: "v0.0.1-0.20180219231006-80d85c5d4d17",
    err: "github.com/rsc/vgotest1@v0.0.1-0.20180219231006-80d85c5d4d17: invalid pseudo-version: tag (v0.0.0) found on revision 80d85c5d4d17 is already canonical, so should not be replaced with a pseudo-version derived from that tag",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1",
    rev: "v1.0.0",
    version: "v1.0.0",
    name: "80d85c5d4d17598a0e9055e7c175a32b415d6128",
    short: "80d85c5d4d17",
    time: time::date(2018, 2, 19, 23, 10, 6, 0, time::utc),
    zip: ["LICENSE", "README.md", "pkg/p.go"],
    zip_sum: "h1:e040hOoWGeuJLawDjK9DW6med+cz9FxMFYDMOVG8ctQ=",
    zip_file_hash: "76fa92777b77fabd24c421ce209f383bca782efbca61c4ebd82564a7acdf502c",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1/v2",
    rev: "v2.0.0",
    version: "v2.0.0",
    name: "45f53230a74ad275c7127e117ac46914c8126160",
    short: "45f53230a74a",
    time: time::date(2018, 7, 19, 1, 21, 27, 0, time::utc),
    err: "missing github.com/rsc/vgotest1/go.mod and .../v2/go.mod at revision v2.0.0",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1",
    rev: "80d85c5",
    version: "v1.0.0",
    name: "80d85c5d4d17598a0e9055e7c175a32b415d6128",
    short: "80d85c5d4d17",
    time: time::date(2018, 2, 19, 23, 10, 6, 0, time::utc),
    zip: ["LICENSE", "README.md", "pkg/p.go"],
    zip_sum: "h1:e040hOoWGeuJLawDjK9DW6med+cz9FxMFYDMOVG8ctQ=",
    zip_file_hash: "76fa92777b77fabd24c421ce209f383bca782efbca61c4ebd82564a7acdf502c",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1",
    rev: "mytag",
    version: "v1.0.0",
    name: "80d85c5d4d17598a0e9055e7c175a32b415d6128",
    short: "80d85c5d4d17",
    time: time::date(2018, 2, 19, 23, 10, 6, 0, time::utc),
    zip: ["LICENSE", "README.md", "pkg/p.go"],
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1/v2",
    rev: "45f53230a",
    version: "v2.0.0",
    name: "45f53230a74ad275c7127e117ac46914c8126160",
    short: "45f53230a74a",
    time: time::date(2018, 7, 19, 1, 21, 27, 0, time::utc),
    err: "missing github.com/rsc/vgotest1/go.mod and .../v2/go.mod at revision v2.0.0",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1/v54321",
    rev: "80d85c5",
    version: "v54321.0.0-20180219231006-80d85c5d4d17",
    name: "80d85c5d4d17598a0e9055e7c175a32b415d6128",
    short: "80d85c5d4d17",
    time: time::date(2018, 2, 19, 23, 10, 6, 0, time::utc),
    err: "missing github.com/rsc/vgotest1/go.mod and .../v54321/go.mod at revision 80d85c5d4d17",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1/submod",
    rev: "v1.0.0",
    err: "unknown revision submod/v1.0.0",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1/submod",
    rev: "v1.0.3",
    err: "unknown revision submod/v1.0.3",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1/submod",
    rev: "v1.0.4",
    version: "v1.0.4",
    name: "8afe2b2efed96e0880ecd2a69b98a53b8c2738b6",
    short: "8afe2b2efed9",
    time: time::date(2018, 2, 19, 23, 12, 7, 0, time::utc),
    gomod: "module \"github.com/vgotest1/submod\" // submod/go.mod\n",
    zip: ["go.mod", "pkg/p.go", "LICENSE"],
    zip_sum: "h1:iMsJ/9uQsk6MnZNnJK311f11QiSlmN92Q2aSjCywuJY=",
    zip_file_hash: "f3e031695245e3f5603df37e78e8779387e08235fede90c4a5a5816cb56337dd",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1",
    rev: "v1.1.0",
    version: "v1.1.0",
    name: "b769f2de407a4db81af9c5de0a06016d60d2ea09",
    short: "b769f2de407a",
    time: time::date(2018, 2, 19, 23, 13, 36, 0, time::utc),
    gomod: "module \"github.com/rsc/vgotest1\" // root go.mod\nrequire \"github.com/rsc/vgotest1/submod\" v1.0.5\n",
    zip: ["LICENSE", "README.md", "go.mod", "pkg/p.go"],
    zip_sum: "h1:M69k7q+8bQ+QUpHov45Z/NoR8rj3DsQJUnXLWvf01+Q=",
    zip_file_hash: "daedaf1cc4b9d2ec2570accec696dcd6846acd83c18d5b8e70e3b56f9db6d0a2",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1/v2",
    rev: "v2.0.1",
    version: "v2.0.1",
    name: "ea65f87c8f52c15ea68f3bdd9925ef17e20d91e9",
    short: "ea65f87c8f52",
    time: time::date(2018, 2, 19, 23, 14, 23, 0, time::utc),
    gomod: "module \"github.com/rsc/vgotest1/v2\" // root go.mod\n",
    zip_sum: "h1:QmgYy/zt+uoWhDpcsgrSVzYFvKtBEjl5zT/FRz9GTzA=",
    zip_file_hash: "94edcb6035aa5666b1e69896c885ea1615ac33b8dc6dda848a4554db54497e59",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1/v2",
    rev: "v2.0.3",
    version: "v2.0.3",
    name: "f18795870fb14388a21ef3ebc1d75911c8694f31",
    short: "f18795870fb1",
    time: time::date(2018, 2, 19, 23, 16, 4, 0, time::utc),
    err: "github.com/rsc/vgotest1/v2/go.mod has non-.../v2 module path \"github.com/rsc/vgotest\" at revision v2.0.3",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1/v2",
    rev: "v2.0.4",
    version: "v2.0.4",
    name: "1f863feb76bc7029b78b21c5375644838962f88d",
    short: "1f863feb76bc",
    time: time::date(2018, 2, 20, 0, 3, 38, 0, time::utc),
    err: "github.com/rsc/vgotest1/go.mod and .../v2/go.mod both have .../v2 module paths at revision v2.0.4",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/vgotest1/v2",
    rev: "v2.0.5",
    version: "v2.0.5",
    name: "2f615117ce481c8efef46e0cc0b4b4dccfac8fea",
    short: "2f615117ce48",
    time: time::date(2018, 2, 20, 0, 3, 59, 0, time::utc),
    gomod: "module \"github.com/rsc/vgotest1/v2\" // v2/go.mod\n",
    zip_sum: "h1:RIEb9q1SUSEQOzMn0zfl/LQxGFWlhWEAdeEguf1MLGU=",
    zip_file_hash: "1025fed3207f0e276d0c22b683c31127086a318b9b7a988d02eb44a0d9fb37c8",
}, CodeRepoTest {
    vcs: "git",
    path: "rsc.io/quote",
    rev: "v1.0.0",
    version: "v1.0.0",
    name: "f488df80bcdbd3e5bafdc24ad7d1e79e83edd7e6",
    short: "f488df80bcdb",
    time: time::date(2018, 2, 14, 0, 45, 20, 0, time::utc),
    gomod: "module \"rsc.io/quote\"\n",
    zip_sum: "h1:haUSojyo3j2M9g7CEUFG8Na09dtn7QKxvPGaPVQdGwM=",
    zip_file_hash: "da4f6166581725af8622e28d77791121f35ce86f8e1f96b4eb4730a9d21280d1",
}, CodeRepoTest {
    vcs: "mod",
    path: "swtch.com/testmod",
    rev: "v1.0.0",
    version: "v1.0.0",
    time: time::date(1972, 7, 18, 12, 34, 56, 0, time::utc),
    gomod: "module \"swtch.com/testmod\"\n",
}, CodeRepoTest {
    vcs: "git",
    path: "golang.org/x/text",
    rev: "4e4a3210bb",
    version: "v0.3.1-0.20180208041248-4e4a3210bb54",
    name: "4e4a3210bb54bb31f6ab2cdca2edcc0b50c420c1",
    short: "4e4a3210bb54",
    time: time::date(2018, 2, 8, 4, 12, 48, 0, time::utc),
    zip_sum: "h1:Yxu6pHX9X2RECiuw/Q5/4uvajuaowck8zOFKXgbfNBk=",
    zip_file_hash: "8977f765f19f226ca9d59ebc23dc0710368b05d39eeb8379a634b6d9960a9749",
}, CodeRepoTest {
    vcs: "git",
    path: "github.com/pkg/errors",
    rev: "v0.8.0",
    version: "v0.8.0",
    name: "645ef00459ed84a119197bfb8d8205042c6df63d",
    short: "645ef00459ed",
    time: time::date(2016, 9, 29, 1, 48, 1, 0, time::utc),
    zip_sum: "h1:WdK/asTD0HN+q6hsWO3/vpuAkAr+tw6aNJNDFFf0+qw=",
    zip_file_hash: "4058869b083e374236200ac34308ed0e19ae25c84f4319e46ccbb15a1d71baa0",
}, CodeRepoTest { vcs: "git", path: "gopkg.in/yaml.v2/abc", err: "invalid module path \"gopkg.in/yaml.v2/abc\"" }, CodeRepoTest {
    vcs: "git",
    path: "github.com/rsc/quote/buggy",
    rev: "c4d4236f",
    err: "missing github.com/rsc/quote/buggy/go.mod at revision c4d4236f9242",
}, CodeRepoTest {
    vcs: "git",
    path: "gopkg.in/yaml.v2",
    rev: "d670f940",
    version: "v2.0.0",
    name: "d670f9405373e636a5a2765eea47fac0c9bc91a4",
    short: "d670f9405373",
    time: time::date(2018, 1, 9, 11, 43, 31, 0, time::utc),
    gomod: "module gopkg.in/yaml.v2\n",
    zip_sum: "h1:uUkhRGrsEyx/laRdeS6YIQKIys8pg+lRSRdVMTYjivs=",
    zip_file_hash: "c3a03a46ec4ddb2595622e90f867ca61c4c04051cce1973f2aa13523b67e09f7",
}, CodeRepoTest {
    vcs: "git",
    path: "gopkg.in/check.v1",
    rev: "20d25e280405",
    version: "v1.0.0-20161208181325-20d25e280405",
    name: "20d25e2804050c1cd24a7eea1e7a6447dd0e74ec",
    short: "20d25e280405",
    time: time::date(2016, 12, 8, 18, 13, 25, 0, time::utc),
    gomod: "module gopkg.in/check.v1\n",
    zip_sum: "h1:829vOVxxusYHC+IqBtkX5mbKtsY9fheQiQn0MZRVLfQ=",
    zip_file_hash: "a9476695abf2135504f33e5f76fd46492723cb3dd8f9cbe0270882090df043a5",
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/go/mod/gitrepo1",
    rev: "master",
    version: "v1.2.4-annotated",
    name: "ede458df7cd0fdca520df19a33158086a8a68e81",
    short: "ede458df7cd0",
    time: time::date(2018, 4, 17, 19, 43, 22, 0, time::utc),
    gomod: "module vcs-test.golang.org/go/mod/gitrepo1\n",
    zip_sum: "h1:YJYZRsM9BHFTlVr8YADjT0cJH8uFIDtoc5NLiVqZEx8=",
    zip_file_hash: "1fef2c2388778e6db76820237a91af3d95ef5995e594a4a8967cfc8205261094",
}, CodeRepoTest {
    vcs: "git",
    path: "gopkg.in/natefinch/lumberjack.v2",
    rev: "v2.1",
    version: "v2.0.0-20170531160350-a96e63847dc3",
    name: "a96e63847dc3c67d17befa69c303767e2f84e54f",
    short: "a96e63847dc3",
    time: time::date(2017, 5, 31, 16, 3, 50, 0, time::utc),
    gomod: "module gopkg.in/natefinch/lumberjack.v2\n",
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/go/v2module/v2",
    rev: "v2.0.0",
    version: "v2.0.0",
    name: "203b91c896acd173aa719e4cdcb7d463c4b090fa",
    short: "203b91c896ac",
    time: time::date(2019, 4, 3, 15, 52, 15, 0, time::utc),
    gomod: "module vcs-test.golang.org/go/v2module/v2\n\ngo 1.12\n",
    zip_sum: "h1:JItBZ+gwA5WvtZEGEbuDL4lUttGtLrs53lmdurq3bOg=",
    zip_file_hash: "5d1a9e8ae8a02f90f044343a485346c155b0b565a11cc27be6e0e304812d2c1f",
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/go/mod/gitrepo1",
    rev: "v2.3.4+incompatible",
    err: "resolves to version v2.0.1+incompatible (v2.3.4 is not a tag)",
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/git/semver-branch.git",
    rev: "v1.0.0",
    err: "resolves to version v0.1.1-0.20220202191944-09c4d8f6938c (v1.0.0 is not a tag)",
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/git/semver-branch.git",
    rev: "v2.0.0+incompatible",
    err: "resolves to version v0.1.0 (v2.0.0 is not a tag)",
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/git/semver-branch.git",
    rev: "v2.0.0",
    err: "resolves to version v0.1.0 (v2.0.0 is not a tag)",
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/git/semver-branch.git",
    rev: "v3.0.0-devel",
    err: "resolves to version v0.1.1-0.20220203155313-d59622f6e4d7 (v3.0.0-devel is not a tag)",
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/git/v2sub.git",
    rev: "80beb17a1603",
    version: "v0.0.0-20220222205507-80beb17a1603",
    name: "80beb17a16036f17a5aedd1bb5bd6d407b3c6dc5",
    short: "80beb17a1603",
    time: time::date(2022, 2, 22, 20, 55, 7, 0, time::utc),
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/git/v2sub.git",
    rev: "v2.0.0",
    err: "module contains a go.mod file, so module path must match major version (\"vcs-test.golang.org/git/v2sub.git/v2\")",
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/git/v2sub.git",
    rev: "v2.0.1-0.20220222205507-80beb17a1603",
    err: "module contains a go.mod file, so module path must match major version (\"vcs-test.golang.org/git/v2sub.git/v2\")",
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/git/v2sub.git",
    rev: "v2.0.0+incompatible",
    version: "v2.0.0+incompatible",
    name: "5fcd3eaeeb391d399f562fd45a50dac9fc34ae8b",
    short: "5fcd3eaeeb39",
    time: time::date(2022, 2, 22, 20, 53, 33, 0, time::utc),
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/git/v2sub.git",
    rev: "v2.0.1-0.20220222205507-80beb17a1603+incompatible",
    version: "v2.0.1-0.20220222205507-80beb17a1603+incompatible",
    name: "80beb17a16036f17a5aedd1bb5bd6d407b3c6dc5",
    short: "80beb17a1603",
    time: time::date(2022, 2, 22, 20, 55, 7, 0, time::utc),
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/git/odd-tags.git",
    rev: "v0.1.0+build-metadata",
    version: "v0.1.1-0.20220223184835-9d863d525bbf",
    name: "9d863d525bbfcc8eda09364738c4032393711a56",
    short: "9d863d525bbf",
    time: time::date(2022, 2, 23, 18, 48, 35, 0, time::utc),
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/git/odd-tags.git",
    rev: "9d863d525bbf",
    version: "v0.1.1-0.20220223184835-9d863d525bbf",
    name: "9d863d525bbfcc8eda09364738c4032393711a56",
    short: "9d863d525bbf",
    time: time::date(2022, 2, 23, 18, 48, 35, 0, time::utc),
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/git/odd-tags.git",
    rev: "latest",
    version: "v0.1.1-0.20220223184835-9d863d525bbf",
    name: "9d863d525bbfcc8eda09364738c4032393711a56",
    short: "9d863d525bbf",
    time: time::date(2022, 2, 23, 18, 48, 35, 0, time::utc),
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/git/odd-tags.git",
    rev: "v2.0.0+incompatible",
    err: "unknown revision v2.0.0",
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/git/odd-tags.git",
    rev: "12d19af20458",
    version: "v2.0.1-0.20220223184802-12d19af20458+incompatible",
    name: "12d19af204585b0db3d2a876ceddf5b9323f5a4a",
    short: "12d19af20458",
    time: time::date(2022, 2, 23, 18, 48, 2, 0, time::utc),
}, CodeRepoTest {
    vcs: "git",
    path: "vcs-test.golang.org/git/odd-tags.git",
    rev: "v3.0.0-20220223184802-12d19af20458",
    version: "v3.0.0-20220223184802-12d19af20458+incompatible",
    name: "12d19af204585b0db3d2a876ceddf5b9323f5a4a",
    short: "12d19af20458",
    time: time::date(2022, 2, 23, 18, 48, 2, 0, time::utc),
}]

export function test_code_repo(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    let tmpdir = t.common.temp_dir()
    let mutable fetcher = new_fetcher()
    for tt in code_repo_tests {
        let f = function(mutable tt: CodeRepoTest) -> (&testing::T) -> unit {
            return function(mutable t: &testing::T) {
                if strings::contains(tt.path, "gopkg.in") {
                    testenv::skip_flaky(t, 54503)
                }
                t.parallel()
                if tt.vcs != "mod" {
                    testenv::must_have_exec_path(t, tt.vcs)
                }
                let ctx = context::background()
                let repo = fetcher.lookup(ctx, "direct", tt.path)
                if tt.mpath == "" {
                    tt.mpath = tt.path
                }
                {
                    let mpath = repo.module_path()
                    if mpath != tt.mpath {
                        t.common.errorf("repo.ModulePath() = %q, want %q", mpath, tt.mpath)
                    }
                }
                let (info, err) = repo.stat(ctx, tt.rev)
                if err != nil {
                    if tt.err != "" {
                        if not strings::contains(err.error(), tt.err) {
                            t.common.fatalf("repoStat(%q): %v, wanted %q", tt.rev, err, tt.err)
                        }
                        return
                    }
                    t.common.fatalf("repo.Stat(%q): %v", tt.rev, err)
                }
                if tt.err != "" {
                    t.common.errorf("repo.Stat(%q): success, wanted error", tt.rev)
                }
                if info.version != tt.version {
                    t.common.errorf("info.Version = %q, want %q", info.version, tt.version)
                }
                if info.name != tt.name {
                    t.common.errorf("info.Name = %q, want %q", info.name, tt.name)
                }
                if info.short != tt.short {
                    t.common.errorf("info.Short = %q, want %q", info.short, tt.short)
                }
                if not info.time.equal(tt.time) {
                    t.common.errorf("info.Time = %v, want %v", info.time, tt.time)
                }
                if tt.gomod != "" or tt.gomod_err != "" {
                    let (data, err) = repo.go_mod(ctx, tt.version)
                    if err != nil and tt.gomod_err == "" {
                        t.common.errorf("repo.GoMod(%q): %v", tt.version, err)
                    } else if err != nil and tt.gomod_err != "" {
                        if err.error() != tt.gomod_err {
                            t.common.errorf("repo.GoMod(%q): %v, want %q", tt.version, err, tt.gomod_err)
                        }
                    } else if tt.gomod_err != "" {
                        t.common.errorf("repo.GoMod(%q) = %q, want error %q", tt.version, data, tt.gomod_err)
                    } else if data as string != tt.gomod {
                        t.common.errorf("repo.GoMod(%q) = %q, want %q", tt.version, data, tt.gomod)
                    }
                }
                let need_hash = not testing::short() and (tt.zip_file_hash != "" or tt.zip_sum != "")
                if tt.zip != nil or tt.zip_err != "" or need_hash {
                    let (mutable f, mutable err) = os::create_temp(tmpdir, tt.version + ".zip.")
                    if err != nil {
                        t.common.fatalf("os.CreateTemp: %v", err)
                    }
                    let zipfile = f.name()
                    defer function() {
                        f.close()
                        os::remove(zipfile)
                    }()
                    let mutable w: io::Writer = nil
                    let mutable h: hash::Hash = nil
                    if need_hash {
                        h = sha256::new()
                        w = io::multi_writer(f, h)
                    } else {
                        w = f
                    }
                    err = repo.zip(ctx, w, tt.version)
                    f.close()
                    if err != nil {
                        if tt.zip_err != "" {
                            if err.error() == tt.zip_err {
                                return
                            }
                            t.common.fatalf("repo.Zip(%q): %v, want error %q", tt.version, err, tt.zip_err)
                        }
                        t.common.fatalf("repo.Zip(%q): %v", tt.version, err)
                    }
                    if tt.zip_err != "" {
                        t.common.errorf("repo.Zip(%q): success, want error %q", tt.version, tt.zip_err)
                    }
                    if tt.zip != nil {
                        let prefix = tt.path + "@" + tt.version + "/"
                        let (mutable z, err) = zip::open_reader(zipfile)
                        if err != nil {
                            t.common.fatalf("open zip %s: %v", zipfile, err)
                        }
                        let mutable names: [string] = nil
                        for file in z.reader.file {
                            if not strings::has_prefix(file.file_header.name, prefix) {
                                t.common.errorf("zip entry %v does not start with prefix %v", file.file_header.name, prefix)
                                continue
                            }
                            names = names.appending(file.file_header.name[prefix.length()..])
                        }
                        z.close()
                        if not reflect::deep_equal(names, tt.zip) {
                            t.common.fatalf("zip = %v\nwant %v\n", names, tt.zip)
                        }
                    }
                    if need_hash {
                        let (sum, err) = dirhash::hash_zip(zipfile, dirhash::hash1)
                        if err != nil {
                            t.common.errorf("repo.Zip(%q): %v", tt.version, err)
                        } else if sum != tt.zip_sum {
                            t.common.errorf("repo.Zip(%q): got file with sum %q, want %q", tt.version, sum, tt.zip_sum)
                        } else {
                            {
                                let zip_file_hash = hex::encode_to_string(h.sum(nil))
                                if zip_file_hash != tt.zip_file_hash {
                                    t.common.errorf("repo.Zip(%q): got file with hash %q, want %q (but content has correct sum)", tt.version, zip_file_hash, tt.zip_file_hash)
                                }
                            }
                        }
                    }
                }
            }
        }
        t.run(strings::replace_all(tt.path, "/", "_") + "/" + tt.rev, f(tt))
        if strings::has_prefix(tt.path, VGOTEST1GIT) {
            for (vcs, alt) in alt_vgotests {
                let mutable alt_test = tt
                alt_test.vcs = vcs
                alt_test.path = alt + strings::trim_prefix(alt_test.path, VGOTEST1GIT)
                if strings::has_prefix(alt_test.mpath, VGOTEST1GIT) {
                    alt_test.mpath = alt + strings::trim_prefix(alt_test.mpath, VGOTEST1GIT)
                }
                let mutable m: {string: string} = nil
                if alt == VGOTEST1HG {
                    m = hgmap
                }
                alt_test.version = remap(alt_test.version, m)
                alt_test.name = remap(alt_test.name, m)
                alt_test.short = remap(alt_test.short, m)
                alt_test.rev = remap(alt_test.rev, m)
                alt_test.err = remap(alt_test.err, m)
                alt_test.gomod_err = remap(alt_test.gomod_err, m)
                alt_test.zip_err = remap(alt_test.zip_err, m)
                alt_test.zip_sum = ""
                alt_test.zip_file_hash = ""
                t.run(strings::replace_all(alt_test.path, "/", "_") + "/" + alt_test.rev, f(alt_test))
            }
        }
    }
}

let hgmap = {
    "github.com/rsc/vgotest1": "vcs-test.golang.org/hg/vgotest1.hg",
    "f18795870fb14388a21ef3ebc1d75911c8694f31": "a9ad6d1d14eb544f459f446210c7eb3b009807c6",
    "ea65f87c8f52c15ea68f3bdd9925ef17e20d91e9": "f1fc0f22021b638d073d31c752847e7bf385def7",
    "b769f2de407a4db81af9c5de0a06016d60d2ea09": "92c7eb888b4fac17f1c6bd2e1060a1b881a3b832",
    "8afe2b2efed96e0880ecd2a69b98a53b8c2738b6": "4e58084d459ae7e79c8c2264d0e8e9a92eb5cd44",
    "2f615117ce481c8efef46e0cc0b4b4dccfac8fea": "879ea98f7743c8eff54f59a918f3a24123d1cf46",
    "80d85c5d4d17598a0e9055e7c175a32b415d6128": "e125018e286a4b09061079a81e7b537070b7ff71",
    "1f863feb76bc7029b78b21c5375644838962f88d": "bf63880162304a9337477f3858f5b7e255c75459",
    "45f53230a74ad275c7127e117ac46914c8126160": "814fce58e83abd5bf2a13892e0b0e1198abefcd4",
}

function remap(mutable name: string, m: {string: string}) -> string {
    if m[name] != "" {
        return m[name]
    }
    if codehost::all_hex(name) {
        for (k, v) in m {
            if strings::has_prefix(k, name) {
                return v[..<name.length()]
            }
        }
    }
    for (k, v) in m {
        name = strings::replace_all(name, k, v)
        if codehost::all_hex(k) {
            name = strings::replace_all(name, k[..<12], v[..<12])
        }
    }
    return name
}

let code_repo_versions_tests: [struct { vcs: string, path: string, prefix: string, versions: [string] }] = [struct { vcs: string, path: string, prefix: string, versions: [string] } { vcs: "git", path: "github.com/rsc/vgotest1", versions: ["v0.0.0", "v0.0.1", "v1.0.0", "v1.0.1", "v1.0.2", "v1.0.3", "v1.1.0"] }, struct { vcs: string, path: string, prefix: string, versions: [string] } {
    vcs: "git",
    path: "github.com/rsc/vgotest1",
    prefix: "v1.0",
    versions: ["v1.0.0", "v1.0.1", "v1.0.2", "v1.0.3"],
}, struct { vcs: string, path: string, prefix: string, versions: [string] } { vcs: "git", path: "github.com/rsc/vgotest1/v2", versions: ["v2.0.0", "v2.0.1", "v2.0.2", "v2.0.3", "v2.0.4", "v2.0.5", "v2.0.6"] }, struct { vcs: string, path: string, prefix: string, versions: [string] } { vcs: "mod", path: "swtch.com/testmod", versions: ["v1.0.0", "v1.1.1"] }, struct { vcs: string, path: string, prefix: string, versions: [string] } { vcs: "git", path: "vcs-test.golang.org/git/odd-tags.git", versions: nil }]

export function test_code_repo_versions(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    let mutable fetcher = new_fetcher()
    for tt in code_repo_versions_tests {
        t.run(strings::replace_all(tt.path, "/", "_"), function(mutable t: &testing::T) {
            if strings::contains(tt.path, "gopkg.in") {
                testenv::skip_flaky(t, 54503)
            }
            t.parallel()
            if tt.vcs != "mod" {
                testenv::must_have_exec_path(t, tt.vcs)
            }
            let ctx = context::background()
            let repo = fetcher.lookup(ctx, "direct", tt.path)
            let (list, err) = repo.versions(ctx, tt.prefix)
            if err != nil {
                t.common.fatalf("Versions(%q): %v", tt.prefix, err)
            }
            if not reflect::deep_equal(list.list, tt.versions) {
                t.common.fatalf("Versions(%q):\nhave %v\nwant %v", tt.prefix, list, tt.versions)
            }
        })
    }
}

let latest_tests: [struct { vcs: string, path: string, version: string, err: string }] = [
    struct { vcs: string, path: string, version: string, err: string } { vcs: "git", path: "github.com/rsc/empty", err: "no commits" },
    struct { vcs: string, path: string, version: string, err: string } { vcs: "git", path: "github.com/rsc/vgotest1", err: "github.com/rsc/vgotest1@v0.0.0-20180219223237-a08abb797a67: invalid version: go.mod has post-v0 module path \"github.com/vgotest1/v2\" at revision a08abb797a67" },
    struct { vcs: string, path: string, version: string, err: string } { vcs: "git", path: "github.com/rsc/vgotest1/v2", err: "github.com/rsc/vgotest1/v2@v2.0.0-20180219223237-a08abb797a67: invalid version: github.com/rsc/vgotest1/go.mod and .../v2/go.mod both have .../v2 module paths at revision a08abb797a67" },
    struct { vcs: string, path: string, version: string, err: string } { vcs: "git", path: "github.com/rsc/vgotest1/subdir", err: "github.com/rsc/vgotest1/subdir@v0.0.0-20180219223237-a08abb797a67: invalid version: missing github.com/rsc/vgotest1/subdir/go.mod at revision a08abb797a67" },
    struct { vcs: string, path: string, version: string, err: string } { vcs: "git", path: "vcs-test.golang.org/git/commit-after-tag.git", version: "v1.0.1-0.20190715211727-b325d8217783" },
    struct { vcs: string, path: string, version: string, err: string } { vcs: "git", path: "vcs-test.golang.org/git/no-tags.git", version: "v0.0.0-20190715212047-e706ba1d9f6d" },
    struct { vcs: string, path: string, version: string, err: string } { vcs: "mod", path: "swtch.com/testmod", version: "v1.1.1" },
    struct { vcs: string, path: string, version: string, err: string } { vcs: "git", path: "vcs-test.golang.org/go/gitreposubdir", version: "v1.2.3" },
    struct { vcs: string, path: string, version: string, err: string } { vcs: "git", path: "vcs-test.golang.org/go/gitreposubdirv2/v2", version: "v2.0.0" }
]

export function test_latest(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    let mutable fetcher = new_fetcher()
    for tt in latest_tests {
        let name = strings::replace_all(tt.path, "/", "_")
        t.run(name, function(mutable t: &testing::T) {
            let tt = tt
            t.parallel()
            if tt.vcs != "mod" {
                testenv::must_have_exec_path(t, tt.vcs)
            }
            let ctx = context::background()
            let repo = fetcher.lookup(ctx, "direct", tt.path)
            let (info, err) = repo.latest(ctx)
            if err != nil {
                if tt.err != "" {
                    if err.error() == tt.err {
                        return
                    }
                    t.common.fatalf("Latest(): %v, want %q", err, tt.err)
                }
                t.common.fatalf("Latest(): %v", err)
            }
            if tt.err != "" {
                t.common.fatalf("Latest() = %v, want error %q", info.version, tt.err)
            }
            if info.version != tt.version {
                t.common.fatalf("Latest() = %v, want %v", info.version, tt.version)
            }
        })
    }
}

// FixedTagsRepo is a fake codehost.Repo that returns a fixed list of tags
struct FixedTagsRepo {
    tags_field: [string],
    export repo: codehost::Repo,
}

export function (self_recv: FixedTagsRepo).check_reuse(ctx: context::Context, old: &codehost::Origin, subdir: string) -> Error {
    return self_recv.repo.check_reuse(ctx, old, subdir)
}

export function (self_recv: FixedTagsRepo).descends_from(ctx: context::Context, rev: string, tag: string) -> (boolean, Error) {
    return self_recv.repo.descends_from(ctx, rev, tag)
}

export function (self_recv: FixedTagsRepo).latest(ctx: context::Context) -> (&codehost::RevInfo, Error) {
    return self_recv.repo.latest(ctx)
}

export function (self_recv: FixedTagsRepo).read_file(ctx: context::Context, rev: string, file: string, max_size: int64) -> ([byte], Error) {
    return self_recv.repo.read_file(ctx, rev, file, max_size)
}

export function (self_recv: FixedTagsRepo).read_zip(ctx: context::Context, rev: string, subdir: string, max_size: int64) -> (io::ReadCloser, Error) {
    return self_recv.repo.read_zip(ctx, rev, subdir, max_size)
}

export function (self_recv: FixedTagsRepo).recent_tag(ctx: context::Context, rev: string, prefix: string, allowed: (string) -> boolean) -> (string, Error) {
    return self_recv.repo.recent_tag(ctx, rev, prefix, allowed)
}

export function (self_recv: FixedTagsRepo).stat(ctx: context::Context, rev: string) -> (&codehost::RevInfo, Error) {
    return self_recv.repo.stat(ctx, rev)
}

export function (ch: &FixedTagsRepo).tags(ctx: context::Context, prefix: string) -> (&codehost::Tags, Error) {
    let mutable tags = &codehost::Tags {}
    for t in ch.tags_field {
        tags.list = tags.list.appending(codehost::Tag { name: t })
    }
    return (tags, nil)
}

export function test_non_canonical_semver(mutable t: &testing::T) {
    t.parallel()
    let ctx = context::background()
    let root = "golang.org/x/issue24476"
    let ch = &FixedTagsRepo { tags_field: ["", "huh?", "1.0.1", "v1.🐕.🐄", "v1", "v0.1", "v1.0.1"] }
    let (cr, mutable err) = new_code_repo(ch, root, "", root)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable v: &Versions = nil
    (v, err) = cr.versions(ctx, "")
    if err != nil {
        t.common.fatal(err)
    }
    if v.list.length() != 1 or v.list[0] != "v1.0.1" {
        t.common.fatal("unexpected versions returned:", v)
    }
}
