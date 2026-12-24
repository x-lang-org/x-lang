# Proof Ledger: StdlibOS

**File:** `formal/XDesign/StdlibOS.lean`
**Namespace:** `XDesign.Stdlib.OS`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibOS.lean
```
**Check result:** exit 0, no errors, no warnings. `lake build` (with `import XDesign.StdlibOS` added to `XDesign.lean`) succeeds: `Build completed successfully (125 jobs)`.
**Checks:** 29 `theorem` declarations; no `sorry`, `admit`, custom `axiom`, or `native_decide`. `#print axioms` on representative theorems (`envLookup_none_iff`, `envLookup_some_mem`, `envLookup_remove_ne`, `envRemove_set_ne`, `envEquals_true_iff`, `envPresent_eq_false_iff`, `isWindows_not_linux`, `isUnix_true_iff`) reports only subsets of `[propext, Classical.choice, Quot.sound]`.

## Source under proof

`stdlib/platform/os/os.x` (module `os`, 138 lines) — process-level environment and
platform information in the stage0 compiler closure.  Pure helpers over
`os_environment`: `os_environment_present`, `os_environment_or`,
`os_environment_equals`, `os_set_environment`, `os_remove_environment`; platform
predicates `os_is_windows`, `os_is_linux`, `os_is_macos`, `os_is_unix` over the
`Platform` record; runtime-backed accessors (`os_program_name`, `os_arguments`,
`os_current_directory`, `os_change_directory`, `os_home_directory`,
`os_temporary_directory`, `os_executable_path`, `os_process_id`,
`os_platform`, `os_available_parallelism`, `os_exit`) call `_runtime_*`
primitives.

## Model conventions and assumptions

- `Env := List (String × String)` is an ordered list of bindings, most recent
  first; it abstracts the operating-system environment block read and written by
  the `_runtime_os_environment` / `_runtime_os_set_environment` /
  `_runtime_os_remove_environment` primitives.  Only the lookup order and
  operations are modelled, not OS-specific storage.
- `envLookup` is `os_environment` (first binding for a name wins, or `none`);
  `envPresent` is `os_environment_present`; `envOr` is `os_environment_or`;
  `envEquals` is `os_environment_equals`.
- `envSet` is `os_set_environment`: a new binding is prepended so the new value
  shadows earlier bindings of the same name.  `envRemove` is
  `os_remove_environment`: it drops every binding with the given name.
- The `Result<unit, Error>` status returned by `os_set_environment`,
  `os_remove_environment`, `os_current_directory`, `os_change_directory` and
  `os_executable_path` is abstracted as an always-succeeds model; status codes
  and `errors.from_runtime` are not modelled.
- `Platform` mirrors the five fields of the X record `Platform` (`name`,
  `architecture`, `pointer_bits` → `pointerBits`, `endian`, `family`).
  `isWindows` / `isLinux` / `isMacos` compare `name` against the string
  constants `"windows"`, `"linux"`, `"macos"`; `isUnix` compares `family`
  against `"unix"`, matching `os_is_*`.
- Runtime-provided values (`os_program_name`, `os_arguments`, process id,
  directories, executable path, available parallelism, exit code) are not
  modelled; they are supplied by the OS rather than computed by the pure X
  helpers.

## Theorem list (29)

**Environment lookup (5):** `envLookup_nil`, `envLookup_cons_eq`,
`envLookup_cons_ne`, `envLookup_some_mem`, `envLookup_none_iff`.

**Presence, fallback and equality (5):** `envPresent_eq_true_iff`,
`envPresent_eq_false_iff`, `envOr_some`, `envOr_none`, `envEquals_true_iff`.

**Setting a variable (6):** `envLookup_set_same`, `envLookup_set_ne`,
`envSet_twice_lookup`, `envPresent_set_same`, `envOr_set_same`,
`envEquals_set_same`.

**Removing a variable (5):** `envRemove_nil`, `envLookup_remove_same`,
`envLookup_remove_ne`, `envPresent_remove_same`, `envRemove_set_ne`.

**Platform description (8):** `isWindows_true_iff`, `isLinux_true_iff`,
`isMacos_true_iff`, `isUnix_true_iff`, `isWindows_not_linux`,
`isWindows_not_macos`, `isLinux_not_macos`, `isWindows_name_ne_linux`.

## Key laws

- **Lookup:** `envLookup_cons_eq` (first binding with a matching name wins),
  `envLookup_cons_ne` (different name falls through), `envLookup_some_mem`
  (a `some` result is an actual membership), `envLookup_none_iff` (`none` iff no
  binding carries that name).
- **Presence / fallback / equality:** `envPresent_eq_true_iff` (present iff some
  lookup value), `envPresent_eq_false_iff` (absent iff `none`), `envOr_some`
  (falls back only when absent), `envOr_none`, `envEquals_true_iff` (equals
  `expected` iff lookup is `some expected`).
- **Set shadows:** `envLookup_set_same` (setting `key` makes `key` read the new
  value), `envLookup_set_ne` (other names unaffected), `envSet_twice_lookup`
  (last write wins), `envPresent_set_same`, `envOr_set_same`,
  `envEquals_set_same`.
- **Remove:** `envLookup_remove_same` (removed name reads `none`),
  `envLookup_remove_ne` (other names unaffected), `envPresent_remove_same`,
  `envRemove_set_ne` (removing a different name preserves a freshly set value).
- **Platform predicates:** `isWindows_true_iff` etc. characterise the `os_is_*`
  tests by name; `isWindows_not_linux`, `isWindows_not_macos`,
  `isLinux_not_macos` show the name predicates are mutually exclusive, and
  `isWindows_name_ne_linux` restates it on `name`.

## Gaps / simplifications (honest)

- Runtime primitives `_runtime_os_*` (FFI to the host OS) are not directly
  verified; the Lean model expresses the observable lookup/update contract of
  the X helpers over `Env`.
- `Result` status handling and `errors.from_runtime` error mapping in
  `os_set_environment`, `os_remove_environment`, `os_current_directory`,
  `os_change_directory`, `os_executable_path` are not modelled; the model
  assumes success.
- OS environment semantics are approximated by case-sensitive string equality
  (matching the X pure helpers); Windows case-insensitive variable names,
  encoding of values, and the snapshot/live nature of the environment block are
  not modelled.
- `os_program_name`, `os_arguments`, `os_home_directory`, `os_temporary_directory`,
  `os_process_id`, `os_available_parallelism`, `os_exit`, and `os_platform`'s
  field values (name/architecture/pointer bits/endian/family) are runtime
  supplied and unconstrained by the model.
- Concurrent mutation of the process environment from multiple threads is not
  modelled.
