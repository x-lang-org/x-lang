/* xllvm MLIR glue (the only C++23 in the project, kept intentionally small).
 *
 * When a real mlir-opt binary is configured, this file drives it to
 * verify the C23 frontend's .mlir output and lower it through the
 * standard MLIR conversion pipeline to LLVM IR:
 *   mlir-opt in.mlir -convert-scf-to-cf -convert-cf-to-llvm \
 *     -convert-func-to-llvm -convert-arith-to-llvm \
 *     -convert-memref-to-llvm -o out.ll
 * Without mlir-opt, the built-in textual lowering in mlir_lower.c is
 * used instead (same LLVM IR semantics for the supported op set).
 */

#include "xllvm/mlir_glue.h"

#include <array>
#include <cstdio>
#include <cstdlib>
#include <string>

namespace {

std::string shell_quote(const std::string &s) {
#ifdef _WIN32
    std::string out = "\"";
    for (char c : s) {
        if (c == '"') out += "\\\"";
        else out += c;
    }
    out += "\"";
    return out;
#else
    std::string out = "'";
    for (char c : s) {
        if (c == '\'') out += "'\\''";
        else out += c;
    }
    out += "'";
    return out;
#endif
}

int run_quiet(const std::string &cmd) {
#ifdef _WIN32
    std::string full = cmd + " >NUL 2>&1";
#else
    std::string full = cmd + " >/dev/null 2>&1";
#endif
    return std::system(full.c_str());
}

} // namespace

extern "C" int xllvm_mlir_opt_available(const char *mlir_opt_path) {
    if (!mlir_opt_path || !*mlir_opt_path) return 0;
    std::string cmd = shell_quote(mlir_opt_path) + " --version";
    return run_quiet(cmd) == 0 ? 1 : 0;
}

extern "C" int xllvm_mlir_opt_lower(const char *mlir_path, const char *ll_path,
                                    const char *mlir_opt_path, char *err,
                                    size_t err_cap) {
    auto fail = [&](const std::string &msg) {
        if (err && err_cap) std::snprintf(err, err_cap, "%s", msg.c_str());
        return 0;
    };
    if (!mlir_path || !ll_path || !mlir_opt_path || !*mlir_opt_path)
        return fail("mlir-opt path is required");
    if (!xllvm_mlir_opt_available(mlir_opt_path))
        return fail(std::string("mlir-opt not runnable: ") + mlir_opt_path);

    std::array<const char *, 8> passes = {
        "--convert-scf-to-cf", "--convert-cf-to-llvm", "--convert-func-to-llvm",
        "--convert-arith-to-llvm", "--convert-memref-to-llvm",
        "--reconcile-unrealized-casts", nullptr, nullptr};
    std::string cmd = shell_quote(mlir_opt_path) + " " + shell_quote(mlir_path);
    for (const char *p : passes) {
        if (!p) break;
        cmd += " ";
        cmd += p;
    }
    cmd += " -o " + shell_quote(ll_path);
    int rc = std::system(cmd.c_str());
    if (rc != 0) return fail("mlir-opt lowering failed (see stderr)");
    return 1;
}
