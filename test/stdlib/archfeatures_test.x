import testing
import archfeatures

function main() {
    testing.is_false(archfeatures_has("not-a-real-cpu-feature"))
    testing.is_false(archfeatures_cpu_feature_detected(""))
    testing.is_false(archfeatures_is_arm_feature_detected("not_a_feature"))
    testing.is_true(archfeatures_has("sse2"))
    testing.is_true(archfeatures_is_x86_feature_detected("sse2"))
    testing.is_true(archfeatures_has("SSE2"))
    testing.is_true(archfeatures_has("sse_2"))
    testing.is_true(archfeatures_has("ssse3"))
    testing.is_true(archfeatures_has("sse4.2"))
    testing.is_true(archfeatures_has("avx"))
    testing.equal(archfeatures_has("avx2"), archfeatures_is_x86_feature_detected("avx2"))
    testing.is_false(archfeatures_has("avx512_4fmaps"))
    testing.is_false(archfeatures_has("avx512er"))
    testing.is_false(archfeatures_has("amx_tile"))
    testing.is_false(archfeatures_has("avx10.2"))
    testing.is_false(archfeatures_is_aarch64_feature_detected("neon"))
    testing.is_false(archfeatures_is_riscv_feature_detected("v"))
    testing.equal(archfeatures_cpu_feature_detected("aes"), archfeatures_is_supported("aes"))
}
