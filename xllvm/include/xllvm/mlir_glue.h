#ifndef XLLVM_GLUE_H
#define XLLVM_GLUE_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/*
 * Small C++23 glue between the C23 compiler and a real mlir-opt binary.
 * When mlir-opt is available it verifies the emitted .mlir module and
 * lowers it to .ll through the standard MLIR conversion pipeline
 * (scf/cf/arith/memref/func -> llvm). Without mlir-opt the built-in
 * textual lowering in mlir_lower.c produces the same LLVM IR.
 *
 * Returns true on success; on failure err (if given) holds a message.
 */
int xllvm_mlir_opt_lower(const char *mlir_path, const char *ll_path,
                         const char *mlir_opt_path, char *err, size_t err_cap);

/* True when `mlir_opt_path` exists and answers `--version` with exit 0. */
int xllvm_mlir_opt_available(const char *mlir_opt_path);

#ifdef __cplusplus
}
#endif

#endif /* XLLVM_GLUE_H */
