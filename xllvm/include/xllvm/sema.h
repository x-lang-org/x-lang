#ifndef XLLVM_SEMA_H
#define XLLVM_SEMA_H

#include "xllvm/ast.h"

/* One local variable slot of a code unit (parameters first, then lets).
 * MLIR generation allocates one slot per entry; top-level lets are globals. */
typedef struct {
    char *name;
    Type *type;
    bool mutable_flag;
    bool is_param;
    bool is_global;
    int global_index;
} LocalSlot;

typedef struct {
    LocalSlot *slots;
    size_t count;
    size_t cap;
} FnLocals;

/* One heap/global stored top-level binding. */
typedef struct {
    char *name;
    Type *type;
    bool mutable_flag;
    bool is_external;
} GlobalSlot;

typedef struct {
    FnLocals *units;   /* one per code unit: functions, methods, top-level */
    size_t count;
    size_t top_unit;   /* index of the top-level initialiser unit */
    GlobalSlot *globals;
    size_t global_count;
} SemaResult;

bool xllvm_sema(Program *prog, const char *filename, SemaResult *out);
void xllvm_sema_free(SemaResult *r);

/* Standard-library packages loaded by the driver.  A qualified reference
 * `pkg.name` resolves to the flattened free function/constant `name` when
 * `pkg` was registered here; unregistered qualifiers keep their ordinary
 * meaning (enum names, receivers).  The driver registers a package only
 * after it resolved `import std.<path>` through the stdlib manifest. */
void xllvm_stdlib_add_package(const char *name);
bool xllvm_stdlib_is_package(const char *name);

ClassDecl *xllvm_find_class(Program *prog, const char *name);
EnumDecl *xllvm_find_enum(Program *prog, const char *name);
int xllvm_enum_variant(EnumDecl *ed, const char *name);
FnDecl *xllvm_find_function(Program *prog, const char *name);
ExternDecl *xllvm_find_extern(Program *prog, const char *name);
FnDecl *xllvm_find_method(ClassDecl *cd, const char *name);
int xllvm_global_index(SemaResult *r, const char *name);

#endif /* XLLVM_SEMA_H */
