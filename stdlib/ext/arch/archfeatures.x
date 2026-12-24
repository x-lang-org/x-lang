// Runtime CPU feature detection helpers (CPUID / Linux auxv).
// Feature names are case-insensitive and ignore underscores/hyphens.

export function archfeatures_cpu_feature_detected(name: string) -> boolean {
    return _runtime_cpu_feature_detected(name)
}

export function archfeatures_has(name: string) -> boolean {
    return _runtime_cpu_feature_detected(name)
}

export function archfeatures_is_supported(name: string) -> boolean {
    return _runtime_cpu_feature_detected(name)
}

export function archfeatures_is_aarch64_feature_detected(feature: string) -> boolean {
    return _runtime_cpu_feature_detected(feature)
}

export function archfeatures_is_arm_feature_detected(feature: string) -> boolean {
    return _runtime_cpu_feature_detected(feature)
}

export function archfeatures_is_loongarch_feature_detected(feature: string) -> boolean {
    return _runtime_cpu_feature_detected(feature)
}

export function archfeatures_is_mips64_feature_detected(feature: string) -> boolean {
    return _runtime_cpu_feature_detected(feature)
}

export function archfeatures_is_mips_feature_detected(feature: string) -> boolean {
    return _runtime_cpu_feature_detected(feature)
}

export function archfeatures_is_powerpc64_feature_detected(feature: string) -> boolean {
    return _runtime_cpu_feature_detected(feature)
}

export function archfeatures_is_powerpc_feature_detected(feature: string) -> boolean {
    return _runtime_cpu_feature_detected(feature)
}

export function archfeatures_is_riscv_feature_detected(feature: string) -> boolean {
    return _runtime_cpu_feature_detected(feature)
}

export function archfeatures_is_s390x_feature_detected(feature: string) -> boolean {
    return _runtime_cpu_feature_detected(feature)
}

export function archfeatures_is_x86_feature_detected(feature: string) -> boolean {
    return _runtime_cpu_feature_detected(feature)
}
