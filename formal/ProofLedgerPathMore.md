# Proof Ledger: StdlibPathMore

**File:** `formal/XDesign/StdlibPathMore.lean`
**Namespace:** `XDesign.Stdlib.PathMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib; imports `XDesign.StdlibNetPath`)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibPathMore.lean
```
**Check result:** exit 0, clean compile (no errors and no warnings).
**Checks:** 45 `theorem` declarations; no `sorry`, `admit`, custom `axiom`, `native_decide`, `List.set`, or `split_ifs`. A temporary `#print axioms` check on five representative theorems
(`slashStyle_windows_roundtrip`, `fileStem_append_extension`, `componentsStyle_no_empty`,
`volumeNameStyle_unc_shape`, `relativeStyle_same`) reported only subsets of
`[propext, Classical.choice, Quot.sound]` (specifically `[propext, Quot.sound]`,
`[propext, Classical.choice, Quot.sound]` ×3, and `[propext, Classical.choice]`).
A full sweep of all 45 declarations reports no `sorryAx` and no user axioms:
3 depend on no axioms (the concrete examples `slashStyle_examples`,
`fileStem_examples`, `split_join_list_examples`), 9 only `[propext]`,
22 `[propext, Classical.choice]`, 5 `[propext, Quot.sound]`, and 6
`[propext, Classical.choice, Quot.sound]`.

## Source under proof

`stdlib/platform/fs/path.x` (module `path`, 726 lines) — pure lexical path
manipulation for the X standard library, part of the stage0-closure module set.
The source explicitly keeps paths as plain strings with no implicit Unicode
normalization and models both POSIX (`/`) and Windows (`/`, `\`, drive letters,
UNC prefixes) styles; `path_clean` is lexical and never touches the file system.

Existing coverage in `formal/XDesign/StdlibNetPath.lean` and
`formal/XDesign/StdlibPlatformFS.lean` (`PlatformDeep`) already models and proves
`path_is_separator`-style separator predicates, `join_style`, `base_name`,
`extension`, `split_style`, the wildcard matcher, platform-selection examples,
and representative examples for `path_root_length_style`,
`path_component_equal`, `clean_style`, `path_split_list_style`, and
`path_volume_name_style`. This file does **not** duplicate those theorem
statements; it supplies complementary laws and models for previously uncovered
pure helpers: slash conversion, file stem, push-component, full list
split/join algebra, root-length/absolute predicate laws (including the Windows
single-leading-separator quirk), component/is-clean/clean structural
non-emptiness, directory name, local-relative predicate, volume-name shape laws,
and relative-path computation.

## Model conventions and assumptions

- Strings are `Str := List Nat` of character codes, reusing the abbreviation and
  conventions of `XDesign.Stdlib.NetPath` (`/` = 47, `\` = 92, `.` = 46,
  `:` = 58, `;` = 59). Source wrappers selecting the platform are represented by
  an explicit `windows : Bool` style parameter, matching the `*_style` source
  functions; no `os.platform()` runtime dispatch is modelled.
- `toSlashStyle`/`fromSlashStyle` map the separator character over the list
  (POSIX is the identity); `fileStemStyle` uses the existing
  `Path.baseName`/`Path.extension` models; `pushComponent` uses `Path.lastOf`
  and `Path.sepChar`; `Path2.cleanStep`/`cleanFold` are reused for the
  component stack of `cleanStyle`; `Path.joinStyle` is reused in
  `relativeStyle` for the final `path_join_style` call.
- `cleanStyle` is a structural reduction of `path_clean_style`: `rootInfo`
  classifies the POSIX/Windows root (UNC, drive-absolute, drive-relative,
  leading separator, or none), skips separators after the root, extracts
  nonempty components with `componentsAux`, folds the component stack with
  `Path2.cleanFold`, and `cleanStackStr` emits the drive-relative special case
  (`root ++ first` without an extra separator) versus generic
  `pushComponent` joins, with `"."` for an empty relative result.
- `componentsStyle` mirrors the source by cleaning, dropping the `"."` result,
  emitting the root slice when `rootLengthStyle > 0`, and splitting the rest
  into separator-free components.
- `isLocalStyle` mirrors the source order: empty, absolute, Windows leading
  separator, Windows letter-colon, then cleaned `".."` or `".."` followed by a
  separator are rejected; everything else is local.
- `volumeLen`/`volumeNameStyle` mirror the index conditions of
  `path_volume_name_style` (POSIX always empty; Windows drive letter-colon wins
  over length/separator checks; UNC requires length ≥ 5, two leading
  separators, a non-separator non-dot third character, then host/share scans).
  `volumeNameStyle w v = v.take (volumeLen w v)`.
- `relativeStyle` mirrors `path_relative_style` with `Option Str` in place of
  `Result<string, Error>`: `none` represents the root-mismatch error and
  `some "."` represents the empty-relative result; the error kind/message string
  is not modelled. It cleans both inputs, compares root prefixes with
  `componentEqualStyle`, strips the root component when present, removes the
  common component prefix with `stripCommon`, emits one `".."` per remaining
  base component plus remaining target components, and joins with
  `Path.joinStyle` (or returns `"."` when empty).
- `decide` is used only for concrete example conjunctions and constant
  facts (no `native_decide`); helper facts inside proofs are local `have`s.

## Theorem list (45)

### 1. Separator normalization (`path_to_slash_style`, `path_from_slash_style`; `path.x:629-675`) — 6 theorems
Modeled: `toSlashStyle`, `fromSlashStyle`, `listSepChar`-independent separator
mapping, and concrete Windows/POSIX examples.
Theorems: `slashStyle_posix`, `slashStyle_length`, `slashStyle_idempotent`,
`slashStyle_no_separators`, `slashStyle_windows_roundtrip`,
`slashStyle_examples`.

### 2. Component equality / ASCII case folding (`path_component_equal`; `path.x:429-457`) — 4 theorems
Modeled: `foldAsciiCase`, `componentEqualStyle` (POSIX exact equality;
Windows equality of ASCII-lowercased maps, including original equality).
Theorems: `foldAsciiCase_idempotent`, `componentEqualStyle_iff`,
`componentEqualStyle_symm`, `componentEqualStyle_trans`.

### 3. Push component and file stem / extension (`path_push_component`, `path_base_name_style`, `path_extension_style`, `path_file_stem_style`; `path.x:87-147`) — 7 theorems
Modeled: `pushComponent` (empty-out, separator-boundary, added-separator
branches); structural decomposition of `Path.extRevAux`; `fileStemStyle`
reusing `Path.baseName`/`Path.extension`.
Theorems: `pushComponent_sep_left`, `pushComponent_nosep_left`,
`pushComponent_nonempty`, `extRevAux_some_decomp_nodot`,
`extension_nonempty_dot_tail`, `fileStem_append_extension`,
`fileStem_examples`.

### 4. Path-list splitting / joining (`path_split_list_style`, `path_join_list_style`; `path.x:303-359`) — 5 theorems
Modeled: `splitOnChar` (keeps empty fields), `splitListStyle` (empty input
special case), `joinWith`/`joinListStyle` (`;` on Windows, `:` on POSIX).
Theorems: `splitOnChar_nosep`, `splitOnChar_concat_sep`,
`splitListStyle_joinListStyle`, `joinListStyle_splitListStyle`,
`split_join_list_examples`.

### 5. Root length and absolute predicates (`path_is_absolute_style`, `path_has_root`, `path_root_length_style`; `path.x:274-301,361-385`) — 4 theorems
Modeled: `rootLengthStyle`, `isAbsoluteStyle`, `hasRootStyle`.
Theorems: `rootLengthStyle_le_length`, `isAbsoluteStyle_implies_rootLength_pos`,
`windows_single_separator_root_quirk`, `isAbsoluteStyle_windows_iff`.

### 6. Clean, components, and is-clean (`path_clean_style`, `path_components_style`, `path_is_clean_style`; `path.x:149-242,387-427`) — 5 theorems
Modeled: `dropSepList`, `rootInfo`, `driveRoot`, `cleanStackStr`,
`componentsAux`/`componentsOf`, `cleanStyle`, `componentsStyle`,
`isCleanStyle`.
Theorems: `cleanStyle_nonempty`, `componentsStyle_no_empty`,
`componentsStyle_examples`, `isCleanStyle_iff`, `isCleanStyle_examples`.

### 7. Directory name (`path_directory_name_style`; `path.x:244-272`) — 3 theorems
Modeled: `trimTrailingSepRev`, `dropWhileNotSep`, `isDrivePrefix`,
`directoryNameCore`, `directoryNameStyle` (including Windows drive-prefix
special case and POSIX/Windows separator normalization).
Theorems: `directoryNameStyle_no_sep`, `directoryNameStyle_snoc_sep`,
`directoryNameStyle_examples`.

### 8. Local-relative predicate (`path_is_local_style`; `path.x:677-708`) — 4 theorems
Modeled: `startsLetterColon`, `isLocalStyle`.
Theorems: `isLocalStyle_implies_not_absolute`,
`isLocalStyle_windows_drive_rejected`,
`isLocalStyle_windows_leading_sep_rejected`, `isLocalStyle_examples`.

### 9. Volume name (`path_volume_name_style`; `path.x:581-627`) — 4 theorems
Modeled: `spanNonSepLen`, `dropSepLen`, `volumeLen`, `volumeNameStyle`.
Theorems: `volumeNameStyle_posix`, `volumeNameStyle_prefix`,
`volumeNameStyle_windows_drive`, `volumeNameStyle_unc_shape`.

### 10. Relative paths (`path_relative_style`; `path.x:459-508`) — 3 theorems
Modeled: `stripCommon`, `relativeStyle` (`Option Str`; root-mismatch `none`,
empty result `"."`; `Path.joinStyle` for joining `".."` and target components).
Theorems: `relativeStyle_same`, `relativeStyle_root_mismatch`,
`relativeStyle_examples`.

## Key laws

- **Slash normalization:** `toSlashStyle`/`fromSlashStyle` are the identity on
  POSIX, preserve length on both styles, are idempotent, remove the forbidden
  separator from Windows outputs (no `\` after `toSlashStyle true`, no `/` after
  `fromSlashStyle true`), and Windows roundtrips map both separator kinds onto a
  single separator direction (`fromSlash(toSlash v)` maps separators to `\`;
  `toSlash(fromSlash v)` maps separators to `/`).
- **Component equality:** exact iff characterization (POSIX equality; Windows
  equality of ASCII-lowercased maps), symmetry, transitivity, and idempotence of
  the ASCII case fold.
- **Push / extension / stem:** `pushComponent` appends directly when the left
  output already ends in a separator, otherwise inserts one; it preserves
  non-emptiness when either side is non-empty. `extRevAux` returns a prefix
  ending at a `.` with no `.` before it; any non-empty extension is `.` followed
  by a dot-free tail; the stem plus the extension reconstructs the base name
  (`fileStem_append_extension`); examples cover POSIX normal, root, dotfile,
  trailing-dot, and Windows drive strings.
- **List split/join:** splitting a separator-free segment returns `[segment]`
  and splitting `a ++ sep :: rest` returns `a :: split(rest)` for
  separator-free `a`; for separator-free parts, `splitListStyle` is a left
  inverse of `joinListStyle` (with the documented empty-join exception handled
  by the hypothesis), and joining the split of any nonempty string reconstructs
  the original string (`joinListStyle_splitListStyle`).
- **Root length/absolute:** `rootLengthStyle w v ≤ v.length`; an absolute path
  has positive root length. On Windows, absolute iff the path begins with two
  separators (either slash/backslash, UNC-style) or `letter ':' separator`
  (drive-absolute). Notably a single leading separator (`\a` or `/a`) has
  `rootLengthStyle = 1` and `hasRootStyle = true` but
  `isAbsoluteStyle = false` — this source quirk is captured by
  `windows_single_separator_root_quirk` (and is why `isLocalStyle` has an
  explicit Windows leading-separator rejection).
- **Clean/components/is-clean:** `cleanStyle` always returns a non-empty list;
  `componentsStyle` has no empty component (root slices are non-empty when
  present; component scanning drops empty runs); `isCleanStyle w v` holds iff
  `v ≠ []` and `cleanStyle w v = v`. Examples cover POSIX roots/dots/dot-dot
  and Windows drive-relative/drive-absolute/UNC forms.
- **Directory name:** paths without separators (including empty) yield `"."`;
  appending a style separator to a non-empty path does not change the directory
  name (trailing separator trimming); examples cover trailing separators,
  all-separator strings, POSIX roots, Windows drive paths (including
  normalization of `/` to `\`), and UNC prefixes.
- **Local predicate:** local implies not absolute; Windows drive-qualified and
  leading-separator paths are rejected; examples cover clean-based `..`
  escapes (`../a`, `a/../../b`, `..\a`), `...` accepted, `./a` accepted after
  cleaning, POSIX/Windows case handling, and empty input.
- **Volume name:** POSIX volume is always empty; `volumeNameStyle` is always a
  prefix of its input (`v = volume ++ rest`); Windows letter-colon always gives
  the two-character drive prefix; a well-formed UNC path
  `\\host\share[rest]` with non-separator non-dot host start, separator-free
  host/share, and empty or separator-led rest yields the exact
  `\\host\share` prefix.
- **Relative paths:** `relativeStyle w v v = some "."` for every input
  (reflexivity); a root-prefix mismatch produces `none`; examples cover Unix
  relative/`..`/root-dot/root-mismatch/case-sensitive component differences and
  Windows case-insensitive roots/components, `..` targets, and cross-drive
  `none`.

## Honest gaps

- **Clean idempotence not proved here:** `cleanStyle_nonempty` and
  `componentsStyle_no_empty` are proved, but `cleanStyle w (cleanStyle w v) =
  cleanStyle w v` (and the resulting implications for `isCleanStyle` of clean
  outputs, `componentsStyle` idempotence, or `relativeStyle` roundtrip
  `clean(base/relative) = target`) is not formalized in this file. The
  structural `rootInfo`/`componentsAux`/`cleanFold` model matches the source
  branch order, but the idempotence argument remains open.
- **Relative result algebra:** only reflexivity, root-mismatch and concrete
  examples are proved; there is no general theorem that joining the relative
  result with the cleaned base equals the cleaned target, and no completeness
  characterization of when `relativeStyle` returns `some` versus `none` beyond
  the root condition and examples. The source `Result` error kind/message
  (`"path.relative: paths have different roots"`) is modelled only as `none`.
- **Volume-name coverage:** the UNC theorem assumes a well-formed host/share
  shape (nonempty, separator-free, host start not `.`/separator, rest empty or
  separator-led); malformed/odd UNC inputs and trailing-dot/edge branches are
  covered only by the model definition and `volumeNameStyle_prefix`, not by a
  full iff characterization. No concrete UNC example theorem is added here
  (the proof is the general `volumeNameStyle_unc_shape` law).
- **Existing-model reuse / scope:** `Path.isSep`, `Path.baseName`,
  `Path.extension`, `Path.extRevAux`, `Path.joinStyle`, `Path2.cleanStep` and
  `Path2.cleanFold` are reused from `XDesign.StdlibNetPath`; the wildcard
  matcher (`path_match_from`), separator predicates/join laws, and
  `PlatformDeep` examples are not re-proved. Platform wrappers
  (`path_is_windows_platform`, `path_separator`, `path_join`, `path_clean`,
  `path_relative`, etc.) select a style from `os.platform()` at runtime and are
  not modelled as stateful dispatch; all theorems are stated for explicit
  `windows : Bool`.
- **Unicode/runtime:** paths are raw `List Nat` character-code lists, so no
  UTF-8/Unicode normalization, encoding validation, filesystem access, or OS
  path-semantics effects are modelled. `path_clean` is purely lexical as in
  source; long-input stack/termination behavior is represented structurally
  (`componentsAux`, `Path2.cleanFold`, `List` recursion), not by executing the
  source's mutable index loops. `path_split_style` and the existing
  `base_name`/`extension`/`split` contracts remain in `StdlibNetPath`.
