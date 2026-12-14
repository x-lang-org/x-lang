module std.internal.cpu

@target(architecture is arm64)
function getisar0() -> uint64 {
    return 0
}

@target(architecture is arm64)
function getisar1() -> uint64 {
    return 0
}

@target(architecture is arm64)
function getpfr0() -> uint64 {
    return 0
}

@target(architecture is arm64)
function get_midr() -> uint64 {
    return 0
}

@target(platform is darwin and not platform is ios)
function sysctlbyname_int32(name: [byte]) -> (int32, int32) {
    return (0, 0)
}

@target(platform is darwin and not platform is ios)
function sysctlbyname_bytes(name: [byte], out: [byte]) -> int32 {
    return 0
}

@target(platform is windows)
function is_processor_feature_present(processor_feature: uint32) -> boolean {
    return false
}

@target(architecture is 386 or architecture is amd64)
function cpuid(eax_arg: uint32, ecx_arg: uint32) -> (uint32, uint32, uint32, uint32) {
    return (0, 0, 0, 0)
}

@target(architecture is 386 or architecture is amd64)
function xgetbv() -> (uint32, uint32) {
    return (0, 0)
}

@target(architecture is 386 or architecture is amd64)
function get_goamd64level() -> int32 {
    return 1
}
