// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/vcs/vcs_test.go
module vcs

import errors
import net.http
import net.http.httptest
import os
import path.filepath
import strings
import testing
import cmd.go.internal.web
import cmd.go.internal.web.intercept

function init() {
    os::setenv("GOVCS", "*:all")
}

// Test that RepoRootForImportPath determines the correct RepoRoot for a given importPath.
// TODO(cmang): Add tests for SVN.
export function test_repo_root_for_import_path(mutable t: &testing::T) {
    let ts = httptest::new_server(http::not_found_handler())
    t.common.cleanup(ts.close)
    let mutable interceptors: [intercept::Interceptor] = nil
    for d in ["hub.jazz.net", "hubajazz.net", "hub2.jazz.net", "different.example.com"] {
        interceptors = interceptors.appending_all([intercept::Interceptor { scheme: "https", from_host: d, to_host: ts.listener.addr().string() }, intercept::Interceptor { scheme: "http", from_host: d, to_host: ts.listener.addr().string() }])
    }
    intercept::enable_test_hooks(interceptors)
    t.common.cleanup(intercept::disable_test_hooks)
    let tests: [struct { path: string, want: &RepoRoot }] = [
        struct { path: string, want: &RepoRoot } { path: "github.com/golang/groupcache", want: &RepoRoot { vcs: vcs_git, repo: "https://github.com/golang/groupcache" } },
        struct { path: string, want: &RepoRoot } { path: "github.com/user/unicode/испытание", want: nil },
        struct { path: string, want: &RepoRoot } { path: "hub.jazz.net/git/user1/pkgname", want: &RepoRoot { vcs: vcs_git, repo: "https://hub.jazz.net/git/user1/pkgname" } },
        struct { path: string, want: &RepoRoot } { path: "hub.jazz.net/git/user1/pkgname/submodule/submodule/submodule", want: &RepoRoot { vcs: vcs_git, repo: "https://hub.jazz.net/git/user1/pkgname" } },
        struct { path: string, want: &RepoRoot } { path: "hub.jazz.net", want: nil },
        struct { path: string, want: &RepoRoot } { path: "hubajazz.net", want: nil },
        struct { path: string, want: &RepoRoot } { path: "hub2.jazz.net", want: nil },
        struct { path: string, want: &RepoRoot } { path: "hub.jazz.net/someotherprefix", want: nil },
        struct { path: string, want: &RepoRoot } { path: "hub.jazz.net/someotherprefix/user1/pkgname", want: nil },
        struct { path: string, want: &RepoRoot } { path: "hub.jazz.net/git/User 1/pkgname", want: nil },
        struct { path: string, want: &RepoRoot } { path: "hub.jazz.net/git/user1/pkg name", want: nil },
        struct { path: string, want: &RepoRoot } { path: "hub.jazz.net/git/user.1/pkgname", want: nil },
        struct { path: string, want: &RepoRoot } { path: "hub.jazz.net/git/user/pkg.name", want: &RepoRoot { vcs: vcs_git, repo: "https://hub.jazz.net/git/user/pkg.name" } },
        struct { path: string, want: &RepoRoot } { path: "hub.jazz.net/git/USER/pkgname", want: nil },
        struct { path: string, want: &RepoRoot } { path: "git.openstack.org/openstack/swift", want: &RepoRoot { vcs: vcs_git, repo: "https://git.openstack.org/openstack/swift" } },
        struct { path: string, want: &RepoRoot } { path: "git.openstack.org/openstack/swift.git", want: &RepoRoot { vcs: vcs_git, repo: "https://git.openstack.org/openstack/swift.git" } },
        struct { path: string, want: &RepoRoot } { path: "git.openstack.org/openstack/swift/go/hummingbird", want: &RepoRoot { vcs: vcs_git, repo: "https://git.openstack.org/openstack/swift" } },
        struct { path: string, want: &RepoRoot } { path: "git.openstack.org", want: nil },
        struct { path: string, want: &RepoRoot } { path: "git.openstack.org/openstack", want: nil },
        struct { path: string, want: &RepoRoot } { path: "git.apache.org/package name/path/to/lib", want: nil },
        struct { path: string, want: &RepoRoot } { path: "git.apache.org/package-name/path/to/lib", want: nil },
        struct { path: string, want: &RepoRoot } { path: "gitbapache.org", want: nil },
        struct { path: string, want: &RepoRoot } { path: "git.apache.org/package-name.git", want: &RepoRoot { vcs: vcs_git, repo: "https://git.apache.org/package-name.git" } },
        struct { path: string, want: &RepoRoot } { path: "git.apache.org/package-name_2.x.git/path/to/lib", want: &RepoRoot { vcs: vcs_git, repo: "https://git.apache.org/package-name_2.x.git" } },
        struct { path: string, want: &RepoRoot } { path: "chiselapp.com/user/kyle/repository/fossilgg", want: &RepoRoot { vcs: vcs_fossil, repo: "https://chiselapp.com/user/kyle/repository/fossilgg" } },
        struct { path: string, want: &RepoRoot } { path: "chiselapp.com/kyle/repository/fossilgg", want: nil },
        struct { path: string, want: &RepoRoot } { path: "chiselapp.com/user/kyle/fossilgg", want: nil },
        struct { path: string, want: &RepoRoot } { path: "bitbucket.org/workspace/pkgname", want: &RepoRoot { vcs: vcs_git, repo: "https://bitbucket.org/workspace/pkgname" } }
    ]
    for test in tests {
        let (got, err) = repo_root_for_import_path(test.path, IGNORE_MOD, web::SECURE_ONLY)
        let want = test.want
        if want == nil {
            if err == nil {
                t.common.errorf("RepoRootForImportPath(%q): Error expected but not received", test.path)
            }
            continue
        }
        if err != nil {
            t.common.errorf("RepoRootForImportPath(%q): %v", test.path, err)
            continue
        }
        if got.vcs.name != want.vcs.name or got.repo != want.repo {
            t.common.errorf("RepoRootForImportPath(%q) = VCS(%s) Repo(%s), want VCS(%s) Repo(%s)", test.path, got.vcs, got.repo, want.vcs, want.repo)
        }
    }
}

// Test that vcs.FromDir correctly inspects a given directory and returns the
// right VCS and repo directory.
export function test_from_dir(mutable t: &testing::T) {
    let tests: [struct { name: string, vcs: string, root: string, create: (string) -> Error }] = [struct { name: string, vcs: string, root: string, create: (string) -> Error } {
        name: "hg",
        vcs: "Mercurial",
        root: ".hg",
        create: mkdir,
    }, struct { name: string, vcs: string, root: string, create: (string) -> Error } {
        name: "git_dir",
        vcs: "Git",
        root: ".git",
        create: mkdir,
    }, struct { name: string, vcs: string, root: string, create: (string) -> Error } {
        name: "git_worktree",
        vcs: "Git",
        root: ".git",
        create: create_git_worktree_file,
    }, struct { name: string, vcs: string, root: string, create: (string) -> Error } {
        name: "svn",
        vcs: "Subversion",
        root: ".svn",
        create: mkdir,
    }, struct { name: string, vcs: string, root: string, create: (string) -> Error } {
        name: "fossil_fslckout",
        vcs: "Fossil",
        root: ".fslckout",
        create: touch,
    }, struct { name: string, vcs: string, root: string, create: (string) -> Error } {
        name: "fossil_FOSSIL_",
        vcs: "Fossil",
        root: "_FOSSIL_",
        create: touch,
    }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let temp_dir = t.common.temp_dir()
            let repo_dir = filepath::join(temp_dir, "example.com")
            {
                let err = mkdir(repo_dir)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let root_path = filepath::join(repo_dir, tt.root)
            {
                let err = tt.create(root_path)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let (got_repo_dir, got_vcs, err) = from_dir(repo_dir, temp_dir)
            if err != nil {
                t.common.fatal(err)
            }
            if got_repo_dir != repo_dir {
                t.common.errorf("RepoDir = %q, want %q", got_repo_dir, repo_dir)
            }
            if got_vcs.name != tt.vcs {
                t.common.errorf("VCS = %q, want %q", got_vcs.name, tt.vcs)
            }
        })
    }
}

function mkdir(path: string) -> Error {
    return os::mkdir(path, 0o755)
}

function touch(path: string) -> Error {
    return os::write_file(path, nil, 0o644)
}

function create_git_worktree_file(path: string) -> Error {
    let gitdir = path + ".worktree"
    {
        let err = mkdir(gitdir)
        if err != nil {
            return err
        }
    }
    return os::write_file(path, ("gitdir: " + gitdir + "\n") as [byte], 0o644)
}

export function test_is_secure(mutable t: &testing::T) {
    let tests: [struct { vcs: &Cmd, url: string, secure: boolean }] = [
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "http://example.com/foo.git", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "https://example.com/foo.git", secure: true },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_svn, url: "http://example.com/svn", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_svn, url: "https://example.com/svn", secure: true },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_hg, url: "http://example.com/foo.hg", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_hg, url: "https://example.com/foo.hg", secure: true },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "ssh://user@example.com/foo.git", secure: true },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "user@server:path/to/repo.git", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "user@server:", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "server:repo.git", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "server:path/to/repo.git", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "example.com:path/to/repo.git", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "path/that/contains/a:colon/repo.git", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_hg, url: "ssh://user@example.com/path/to/repo.hg", secure: true },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_fossil, url: "http://example.com/foo", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_fossil, url: "https://example.com/foo", secure: true }
    ]
    for test in tests {
        let secure = test.vcs.is_secure(test.url)
        if secure != test.secure {
            t.common.errorf("%s isSecure(%q) = %t; want %t", test.vcs, test.url, secure, test.secure)
        }
    }
}

export function test_is_secure_git_allow_protocol(mutable t: &testing::T) {
    let tests: [struct { vcs: &Cmd, url: string, secure: boolean }] = [
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "http://example.com/foo.git", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "https://example.com/foo.git", secure: true },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_svn, url: "http://example.com/svn", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_svn, url: "https://example.com/svn", secure: true },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_hg, url: "http://example.com/foo.hg", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_hg, url: "https://example.com/foo.hg", secure: true },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "user@server:path/to/repo.git", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "user@server:", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "server:repo.git", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "server:path/to/repo.git", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "example.com:path/to/repo.git", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "path/that/contains/a:colon/repo.git", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_hg, url: "ssh://user@example.com/path/to/repo.hg", secure: true },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "ssh://user@example.com/foo.git", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_git, url: "foo://example.com/bar.git", secure: true },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_hg, url: "foo://example.com/bar.hg", secure: false },
        struct { vcs: &Cmd, url: string, secure: boolean } { vcs: vcs_svn, url: "foo://example.com/svn", secure: false }
    ]
    defer os::unsetenv("GIT_ALLOW_PROTOCOL")
    os::setenv("GIT_ALLOW_PROTOCOL", "https:foo")
    for test in tests {
        let secure = test.vcs.is_secure(test.url)
        if secure != test.secure {
            t.common.errorf("%s isSecure(%q) = %t; want %t", test.vcs, test.url, secure, test.secure)
        }
    }
}

export function test_match_go_import(mutable t: &testing::T) {
    let tests: [struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error }] = [struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error } { imports: [MetaImport { prefix: "example.com/user/foo", vcs: "git", repo_root: "https://example.com/repo/target" }], path: "example.com/user/foo", mi: MetaImport { prefix: "example.com/user/foo", vcs: "git", repo_root: "https://example.com/repo/target" } }, struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error } { imports: [MetaImport { prefix: "example.com/user/foo", vcs: "git", repo_root: "https://example.com/repo/target" }], path: "example.com/user/foo/", mi: MetaImport { prefix: "example.com/user/foo", vcs: "git", repo_root: "https://example.com/repo/target" } }, struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error } { imports: [MetaImport { prefix: "example.com/user/foo", vcs: "git", repo_root: "https://example.com/repo/target" }, MetaImport { prefix: "example.com/user/fooa", vcs: "git", repo_root: "https://example.com/repo/target" }], path: "example.com/user/foo", mi: MetaImport { prefix: "example.com/user/foo", vcs: "git", repo_root: "https://example.com/repo/target" } }, struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error } { imports: [MetaImport { prefix: "example.com/user/foo", vcs: "git", repo_root: "https://example.com/repo/target" }, MetaImport { prefix: "example.com/user/fooa", vcs: "git", repo_root: "https://example.com/repo/target" }], path: "example.com/user/fooa", mi: MetaImport { prefix: "example.com/user/fooa", vcs: "git", repo_root: "https://example.com/repo/target" } }, struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error } { imports: [MetaImport { prefix: "example.com/user/foo", vcs: "git", repo_root: "https://example.com/repo/target" }, MetaImport { prefix: "example.com/user/foo/bar", vcs: "git", repo_root: "https://example.com/repo/target" }], path: "example.com/user/foo/bar", err: errors::new("should not be allowed to create nested repo") }, struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error } { imports: [MetaImport { prefix: "example.com/user/foo", vcs: "git", repo_root: "https://example.com/repo/target" }, MetaImport { prefix: "example.com/user/foo/bar", vcs: "git", repo_root: "https://example.com/repo/target" }], path: "example.com/user/foo/bar/baz", err: errors::new("should not be allowed to create nested repo") }, struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error } { imports: [MetaImport { prefix: "example.com/user/foo", vcs: "git", repo_root: "https://example.com/repo/target" }, MetaImport { prefix: "example.com/user/foo/bar", vcs: "git", repo_root: "https://example.com/repo/target" }], path: "example.com/user/foo/bar/baz/qux", err: errors::new("should not be allowed to create nested repo") }, struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error } { imports: [MetaImport { prefix: "example.com/user/foo", vcs: "git", repo_root: "https://example.com/repo/target" }, MetaImport { prefix: "example.com/user/foo/bar", vcs: "git", repo_root: "https://example.com/repo/target" }], path: "example.com/user/foo/bar/baz/", err: errors::new("should not be allowed to create nested repo") }, struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error } { imports: [MetaImport { prefix: "example.com/user/foo", vcs: "git", repo_root: "https://example.com/repo/target" }, MetaImport { prefix: "example.com/user/foo/bar", vcs: "git", repo_root: "https://example.com/repo/target" }], path: "example.com", err: errors::new("pathologically short path") }, struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error } { imports: [MetaImport { prefix: "example.com/user/foo", vcs: "git", repo_root: "https://example.com/repo/target" }], path: "different.example.com/user/foo", err: errors::new("meta tags do not match import path") }, struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error } { imports: [MetaImport { prefix: "myitcv.io/blah2", vcs: "mod", repo_root: "https://raw.githubusercontent.com/myitcv/pubx/master" }, MetaImport { prefix: "myitcv.io", vcs: "git", repo_root: "https://github.com/myitcv/x" }], path: "myitcv.io/blah2/foo", mi: MetaImport { prefix: "myitcv.io/blah2", vcs: "mod", repo_root: "https://raw.githubusercontent.com/myitcv/pubx/master" } }, struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error } { imports: [MetaImport { prefix: "myitcv.io/blah2", vcs: "mod", repo_root: "https://raw.githubusercontent.com/myitcv/pubx/master" }, MetaImport { prefix: "myitcv.io", vcs: "git", repo_root: "https://github.com/myitcv/x" }], path: "myitcv.io/other", mi: MetaImport { prefix: "myitcv.io", vcs: "git", repo_root: "https://github.com/myitcv/x" } }, struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error } { imports: [MetaImport {
        prefix: "example.com/user/foo",
        vcs: "git",
        repo_root: "https://example.com/repo/target",
        sub_dir: "subdir",
    }], path: "example.com/user/foo", mi: MetaImport {
        prefix: "example.com/user/foo",
        vcs: "git",
        repo_root: "https://example.com/repo/target",
        sub_dir: "subdir",
    } }, struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error } { imports: [MetaImport {
        prefix: "example.com/user/foo",
        vcs: "git",
        repo_root: "https://example.com/repo/target",
        sub_dir: "foo/subdir",
    }], path: "example.com/user/foo", mi: MetaImport {
        prefix: "example.com/user/foo",
        vcs: "git",
        repo_root: "https://example.com/repo/target",
        sub_dir: "foo/subdir",
    } }, struct { imports: [MetaImport], path: string, mi: MetaImport, err: Error } { imports: [MetaImport {
        prefix: "example.com/user/foo",
        vcs: "git",
        repo_root: "https://example.com/repo/target",
        sub_dir: "subdir",
    }, MetaImport { prefix: "example.com/user/foo", vcs: "git", repo_root: "https://example.com/repo/target", sub_dir: "" }], path: "example.com/user/foo", err: errors::new("multiple meta tags match import path") }]
    for test in tests {
        let (mi, err) = match_go_import(test.imports, test.path)
        if mi != test.mi {
            t.common.errorf("unexpected metaImport; got %v, want %v", mi, test.mi)
        }
        let got = err
        let want = test.err
        if (got == nil) != (want == nil) {
            t.common.errorf("unexpected error; got %v, want %v", got, want)
        }
    }
}

export function test_validate_repo_root(mutable t: &testing::T) {
    let tests: [struct { root: string, ok: boolean }] = [
        struct { root: string, ok: boolean } { root: "", ok: false },
        struct { root: string, ok: boolean } { root: "http://", ok: true },
        struct { root: string, ok: boolean } { root: "git+ssh://", ok: true },
        struct { root: string, ok: boolean } { root: "http#://", ok: false },
        struct { root: string, ok: boolean } { root: "-config", ok: false },
        struct { root: string, ok: boolean } { root: "-config://", ok: false }
    ]
    for test in tests {
        let err = validate_repo_root(test.root)
        let ok = err == nil
        if ok != test.ok {
            let mutable want = "error"
            if test.ok {
                want = "nil"
            }
            t.common.errorf("validateRepoRoot(%q) = %q, want %s", test.root, err, want)
        }
    }
}

export function test_validate_repo_sub_dir(mutable t: &testing::T) {
    let tests: [struct { subdir: string, ok: boolean }] = [struct { subdir: string, ok: boolean } { subdir: "", ok: true }, struct { subdir: string, ok: boolean } { subdir: "sub/dir", ok: true }, struct { subdir: string, ok: boolean } { subdir: "/leading/slash", ok: false }, struct { subdir: string, ok: boolean } { subdir: "-leading/hyphen", ok: false }]
    for test in tests {
        let err = validate_repo_sub_dir(test.subdir)
        let ok = err == nil
        if ok != test.ok {
            let mutable want = "error"
            if test.ok {
                want = "nil"
            }
            t.common.errorf("validateRepoSubDir(%q) = %q, want %s", test.subdir, err, want)
        }
    }
}

let govcs_tests: [struct { govcs: string, path: string, vcs: string, ok: boolean }] = [struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "private:all",
    path: "is-public.com/foo",
    vcs: "zzz",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "private:all",
    path: "is-private.com/foo",
    vcs: "zzz",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "public:all",
    path: "is-public.com/foo",
    vcs: "zzz",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "public:all",
    path: "is-private.com/foo",
    vcs: "zzz",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "public:all,private:none",
    path: "is-public.com/foo",
    vcs: "zzz",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "public:all,private:none",
    path: "is-private.com/foo",
    vcs: "zzz",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "*:all",
    path: "is-public.com/foo",
    vcs: "zzz",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "golang.org:git",
    path: "golang.org/x/text",
    vcs: "zzz",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "golang.org:git",
    path: "golang.org/x/text",
    vcs: "git",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "golang.org:zzz",
    path: "golang.org/x/text",
    vcs: "zzz",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "golang.org:zzz",
    path: "golang.org/x/text",
    vcs: "git",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "golang.org:zzz",
    path: "golang.org/x/text",
    vcs: "zzz",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "golang.org:zzz",
    path: "golang.org/x/text",
    vcs: "git",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "golang.org:git|hg",
    path: "golang.org/x/text",
    vcs: "hg",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "golang.org:git|hg",
    path: "golang.org/x/text",
    vcs: "git",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "golang.org:git|hg",
    path: "golang.org/x/text",
    vcs: "zzz",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "golang.org:all",
    path: "golang.org/x/text",
    vcs: "hg",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "golang.org:all",
    path: "golang.org/x/text",
    vcs: "git",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "golang.org:all",
    path: "golang.org/x/text",
    vcs: "zzz",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:git",
    path: "other.xyz/p/x",
    vcs: "git",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:git",
    path: "unexpected.com",
    vcs: "git",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:git",
    path: "golang.org/x/text",
    vcs: "zzz",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:git",
    path: "golang.org/x/text",
    vcs: "git",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:zzz",
    path: "golang.org/x/text",
    vcs: "zzz",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:zzz",
    path: "golang.org/x/text",
    vcs: "git",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:git|hg",
    path: "golang.org/x/text",
    vcs: "hg",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:git|hg",
    path: "golang.org/x/text",
    vcs: "git",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:git|hg",
    path: "golang.org/x/text",
    vcs: "zzz",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:all",
    path: "golang.org/x/text",
    vcs: "hg",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:all",
    path: "golang.org/x/text",
    vcs: "git",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:all",
    path: "golang.org/x/text",
    vcs: "zzz",
    ok: true,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:git",
    path: "golang.org/y/text",
    vcs: "zzz",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:git",
    path: "golang.org/y/text",
    vcs: "git",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:zzz",
    path: "golang.org/y/text",
    vcs: "zzz",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:zzz",
    path: "golang.org/y/text",
    vcs: "git",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:git|hg",
    path: "golang.org/y/text",
    vcs: "hg",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:git|hg",
    path: "golang.org/y/text",
    vcs: "git",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:git|hg",
    path: "golang.org/y/text",
    vcs: "zzz",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:all",
    path: "golang.org/y/text",
    vcs: "hg",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:all",
    path: "golang.org/y/text",
    vcs: "git",
    ok: false,
}, struct { govcs: string, path: string, vcs: string, ok: boolean } {
    govcs: "other.xyz/p:none,golang.org/x:all",
    path: "golang.org/y/text",
    vcs: "zzz",
    ok: false,
}]

export function test_govcs(mutable t: &testing::T) {
    for tt in govcs_tests {
        let (mutable cfg, err) = parse_govcs(tt.govcs)
        if err != nil {
            t.common.errorf("parseGOVCS(%q): %v", tt.govcs, err)
            continue
        }
        let private = strings::has_prefix(tt.path, "is-private")
        let ok = cfg.allow(tt.path, private, tt.vcs)
        if ok != tt.ok {
            t.common.errorf("parseGOVCS(%q).allow(%q, %v, %q) = %v, want %v", tt.govcs, tt.path, private, tt.vcs, ok, tt.ok)
        }
    }
}

let govcs_errors: [struct { s: string, err: string }] = [
    struct { s: string, err: string } { s: ",", err: "empty entry in GOVCS" },
    struct { s: string, err: string } { s: ",x", err: "empty entry in GOVCS" },
    struct { s: string, err: string } { s: "x,", err: "malformed entry in GOVCS (missing colon): \"x\"" },
    struct { s: string, err: string } { s: "x:y,", err: "empty entry in GOVCS" },
    struct { s: string, err: string } { s: "x", err: "malformed entry in GOVCS (missing colon): \"x\"" },
    struct { s: string, err: string } { s: "x:", err: "empty VCS list in GOVCS: \"x:\"" },
    struct { s: string, err: string } { s: "x:|", err: "empty VCS name in GOVCS: \"x:|\"" },
    struct { s: string, err: string } { s: "x:y|", err: "empty VCS name in GOVCS: \"x:y|\"" },
    struct { s: string, err: string } { s: "x:|y", err: "empty VCS name in GOVCS: \"x:|y\"" },
    struct { s: string, err: string } { s: "x:y,z:", err: "empty VCS list in GOVCS: \"z:\"" },
    struct { s: string, err: string } { s: "x:y,z:|", err: "empty VCS name in GOVCS: \"z:|\"" },
    struct { s: string, err: string } { s: "x:y,z:|w", err: "empty VCS name in GOVCS: \"z:|w\"" },
    struct { s: string, err: string } { s: "x:y,z:w|", err: "empty VCS name in GOVCS: \"z:w|\"" },
    struct { s: string, err: string } { s: "x:y,z:w||v", err: "empty VCS name in GOVCS: \"z:w||v\"" },
    struct { s: string, err: string } { s: "x:y,x:z", err: "unreachable pattern in GOVCS: \"x:z\" after \"x:y\"" }
]

export function test_govcs_errors(mutable t: &testing::T) {
    for tt in govcs_errors {
        let (_, err) = parse_govcs(tt.s)
        if err == nil or not strings::contains(err.error(), tt.err) {
            t.common.errorf("parseGOVCS(%s): err=%v, want %v", tt.s, err, tt.err)
        }
    }
}
