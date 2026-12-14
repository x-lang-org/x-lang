// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:generate go test . -run=^TestGenerated$ -fix

// Translated from go1.27.5 src/internal/platform/supported.go
module platform

// An OSArch is a pair of GOOS and GOARCH values indicating a platform.
export struct OSArch {
    export goos: string,
    export goarch: string,
}

export function (p: OSArch).string() -> string {
    return p.goos + "/" + p.goarch
}

// race_detector_supported reports whether goos/goarch supports the race
// detector. There is a copy of this function in cmd/dist/test.go.
// Race detector only supports 48-bit VMA on arm64. But it will always
// return true for arm64, because we don't have VMA size information during
// the compile time.
export function race_detector_supported(goos: string, goarch: string) -> boolean {
    when goos is {
        "linux" => {
            return goarch == "amd64" or goarch == "arm64" or goarch == "loong64" or goarch == "ppc64le" or goarch == "riscv64" or goarch == "s390x"
        }
        "darwin" => {
            return goarch == "amd64" or goarch == "arm64"
        }
        "freebsd" | "netbsd" | "windows" => {
            return goarch == "amd64"
        }
        _ => {
            return false
        }
    }
}

// m_san_supported reports whether goos/goarch supports the memory
// sanitizer option.
export function m_san_supported(goos: string, goarch: string) -> boolean {
    when goos is {
        "linux" => {
            return goarch == "amd64" or goarch == "arm64" or goarch == "loong64"
        }
        "freebsd" => {
            return goarch == "amd64"
        }
        _ => {
            return false
        }
    }
}

// a_san_supported reports whether goos/goarch supports the address
// sanitizer option.
export function a_san_supported(goos: string, goarch: string) -> boolean {
    when goos is {
        "linux" => {
            return goarch == "arm64" or goarch == "amd64" or goarch == "loong64" or goarch == "riscv64" or goarch == "ppc64le"
        }
        _ => {
            return false
        }
    }
}

// fips140_supported reports whether goos/goarch supports FIPS 140-3 mode.
// It does not consider non-platform constraints such as the purego build tag,
// -asan, or GOEXPERIMENT=boringcrypto.
// There is a copy of this function in cmd/dist/test.go.
export function fips140_supported(goos: string, goarch: string) -> boolean {
    when {
        goarch == "wasm" | goos == "windows" and goarch == "386" | goos == "openbsd" | goos == "aix" => {
            return false
        }
    }
    return true
}

// fuzz_supported reports whether goos/goarch supports fuzzing
// ('go test -fuzz=.').
export function fuzz_supported(goos: string, goarch: string) -> boolean {
    when goos is {
        "darwin" | "freebsd" | "linux" | "openbsd" | "windows" => {
            return true
        }
        _ => {
            return false
        }
    }
}

// fuzz_instrumented reports whether fuzzing on goos/goarch uses coverage
// instrumentation. (FuzzInstrumented implies FuzzSupported.)
export function fuzz_instrumented(goos: string, goarch: string) -> boolean {
    when goarch is {
        "amd64" | "arm64" | "loong64" => {
            return fuzz_supported(goos, goarch)
        }
        _ => {
            return false
        }
    }
}

// must_link_external reports whether goos/goarch requires external linking
// with or without cgo dependencies.
export function must_link_external(goos: string, goarch: string, with_cgo: boolean) -> boolean {
    if with_cgo {
        when goarch is {
            "mips" | "mipsle" | "mips64" | "mips64le" => {
                return true
            }
            "ppc64" => {
                if goos == "aix" {
                    return true
                }
            }
        }
        when goos is {
            "android" => {
                return true
            }
            "dragonfly" => {
                return true
            }
        }
    }
    when goos is {
        "android" => {
            if goarch != "arm64" {
                return true
            }
        }
        "ios" => {
            if goarch == "arm64" {
                return true
            }
        }
    }
    return false
}

// build_mode_supported reports whether goos/goarch supports the given build mode
// using the given compiler.
// There is a copy of this function in cmd/dist/test.go.
export function build_mode_supported(compiler: string, buildmode: string, goos: string, goarch: string) -> boolean {
    if compiler == "gccgo" {
        return true
    }
    {
        let (_, ok) = dist_info[OSArch { goos: goos, goarch: goarch }]
        if not ok {
            return false
        }
    }
    let platform = goos + "/" + goarch
    when buildmode is {
        "archive" => {
            return true
        }
        "c-archive" => {
            when goos is {
                "aix" | "darwin" | "ios" | "windows" => {
                    return true
                }
                "linux" => {
                    when goarch is {
                        "386" | "amd64" | "arm" | "armbe" | "arm64" | "arm64be" | "loong64" | "ppc64" | "ppc64le" | "riscv64" | "s390x" => {
                            return true
                        }
                        _ => {
                            return false
                        }
                    }
                }
                "freebsd" => {
                    return goarch == "amd64"
                }
            }
            return false
        }
        "c-shared" => {
            when platform is {
                "linux/amd64" | "linux/arm" | "linux/arm64" | "linux/loong64" | "linux/386" | "linux/ppc64" | "linux/ppc64le" | "linux/riscv64" | "linux/s390x" | "android/amd64" | "android/arm" | "android/arm64" | "android/386" | "freebsd/amd64" | "darwin/amd64" | "darwin/arm64" | "windows/amd64" | "windows/386" | "windows/arm64" | "wasip1/wasm" => {
                    return true
                }
            }
            return false
        }
        "default" => {
            return true
        }
        "exe" => {
            return true
        }
        "pie" => {
            when platform is {
                "linux/386" | "linux/amd64" | "linux/arm" | "linux/arm64" | "linux/loong64" | "linux/ppc64" | "linux/ppc64le" | "linux/riscv64" | "linux/s390x" | "android/amd64" | "android/arm" | "android/arm64" | "android/386" | "freebsd/amd64" | "darwin/amd64" | "darwin/arm64" | "ios/amd64" | "ios/arm64" | "aix/ppc64" | "openbsd/arm64" | "windows/386" | "windows/amd64" | "windows/arm64" => {
                    return true
                }
            }
            return false
        }
        "shared" => {
            when platform is {
                "linux/386" | "linux/amd64" | "linux/arm" | "linux/arm64" | "linux/ppc64" | "linux/ppc64le" | "linux/s390x" => {
                    return true
                }
            }
            return false
        }
        "plugin" => {
            when platform is {
                "linux/amd64" | "linux/arm" | "linux/arm64" | "linux/386" | "linux/loong64" | "linux/riscv64" | "linux/s390x" | "linux/ppc64" | "linux/ppc64le" | "android/amd64" | "android/386" | "darwin/amd64" | "darwin/arm64" | "freebsd/amd64" => {
                    return true
                }
            }
            return false
        }
        _ => {
            return false
        }
    }
}

export function internal_link_pie_supported(goos: string, goarch: string) -> boolean {
    when goos + "/" + goarch is {
        "android/arm64" | "darwin/amd64" | "darwin/arm64" | "linux/amd64" | "linux/arm64" | "linux/loong64" | "linux/ppc64" | "linux/ppc64le" | "linux/s390x" | "windows/386" | "windows/amd64" | "windows/arm64" => {
            return true
        }
    }
    return false
}

// default_pie reports whether goos/goarch produces a PIE binary when using the
// "default" buildmode. On Windows this is affected by -race,
// so force the caller to pass that in to centralize that choice.
export function default_pie(goos: string, goarch: string, is_race: boolean) -> boolean {
    when goos is {
        "android" | "ios" => {
            return true
        }
        "windows" => {
            if is_race {
                return false
            }
            return true
        }
        "darwin" => {
            return true
        }
    }
    return false
}

// executable_has_dwarf reports whether the linked executable includes DWARF
// symbols on goos/goarch.
export function executable_has_dwarf(goos: string, goarch: string) -> boolean {
    when goos is {
        "plan9" | "ios" => {
            return false
        }
    }
    return true
}

// OsArchInfo describes information about an OSArch extracted from cmd/dist and
// stored in the generated distInfo map.
struct OsArchInfo {
    export cgo_supported: boolean,
    export first_class: boolean,
    export broken: boolean,
}

// cgo_supported reports whether goos/goarch supports cgo.
export function cgo_supported(goos: string, goarch: string) -> boolean {
    return dist_info[OSArch { goos: goos, goarch: goarch }].cgo_supported
}

// first_class reports whether goos/goarch is considered a “first class” port.
// (See https://go.dev/wiki/PortingPolicy#first-class-ports.)
export function first_class(goos: string, goarch: string) -> boolean {
    return dist_info[OSArch { goos: goos, goarch: goarch }].first_class
}

// broken reports whether goos/goarch is considered a broken port.
// (See https://go.dev/wiki/PortingPolicy#broken-ports.)
export function broken(goos: string, goarch: string) -> boolean {
    return dist_info[OSArch { goos: goos, goarch: goarch }].broken
}
