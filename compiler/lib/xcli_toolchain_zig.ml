(* Pure OCaml Zig toolchain driver: `x zig <command>` (mirrors
   compiler/stage1/src/stage1_toolchain_zig.x).

   `init`, `targets`, `env` (fallback), `zen` and `version` are implemented
   natively in X; build/build-exe/build-lib/build-obj/test/fmt/run/cc/ar/
   ast-check/translate-c validate arguments and forward to the host `zig`
   tool (found on PATH or via X_ZIG). *)

open Xcli_toolchain_util

let cmd = "zig"


let zig_fail msg = fail_usage ~cmd:"zig" msg

let zig_tool () =
  match Sys.getenv_opt "X_ZIG" with
  | Some s when String.trim s <> "" -> s
  | _ -> "zig"

let forward_zig sub args =
  let prog = zig_tool () in
  match which prog with
  | None ->
      Printf.eprintf "x zig %s: host `zig` tool not found on PATH (set X_ZIG to override)\n" sub;
      2
  | Some _ -> (
      try run_inherit prog (sub :: args)
      with Failure msg ->
        Printf.eprintf "x zig %s: %s\n" sub msg;
        2)

(* ---- zig init (native) -------------------------------------------------- *)

let zig_build_zig name =
  "const std = @import(\"std\");\n\n"
  ^ "pub fn build(b: *std.Build) void {\n"
  ^ "    const target = b.standardTargetOptions(.{});\n"
  ^ "    const optimize = b.standardOptimizeOption(.{});\n\n"
  ^ "    const exe = b.addExecutable(.{\n"
  ^ "        .name = \"" ^ name ^ "\",\n"
  ^ "        .root_module = b.createModule(.{\n"
  ^ "            .root_source_file = b.path(\"src/main.zig\"),\n"
  ^ "            .target = target,\n"
  ^ "            .optimize = optimize,\n"
  ^ "        }),\n"
  ^ "    });\n"
  ^ "    b.installArtifact(exe);\n\n"
  ^ "    const run_cmd = b.addRunArtifact(exe);\n"
  ^ "    run_cmd.step.dependOn(b.getInstallStep());\n"
  ^ "    run_cmd.addPassthruArgs();\n"
  ^ "    const run_step = b.step(\"run\", \"Run the app\");\n"
  ^ "    run_step.dependOn(&run_cmd.step);\n\n"
  ^ "    const unit_tests = b.addTest(.{\n"
  ^ "        .root_module = b.createModule(.{\n"
  ^ "            .root_source_file = b.path(\"src/main.zig\"),\n"
  ^ "            .target = target,\n"
  ^ "            .optimize = optimize,\n"
  ^ "        }),\n"
  ^ "    });\n"
  ^ "    const run_unit_tests = b.addRunArtifact(unit_tests);\n"
  ^ "    const test_step = b.step(\"test\", \"Run unit tests\");\n"
  ^ "    test_step.dependOn(&run_unit_tests.step);\n"
  ^ "}\n"

let zig_fingerprint name =
  (* Zig 0.17 package fingerprint is a packed struct { id: u32, checksum: u32 }
     whose integer value has the CRC-32 of the package name in the high 32
     bits and a non-zero id in the low 32 bits
     (std.Build.Package.Fingerprint.validate). *)
  let checksum = crc32_string name in
  let id = (checksum lxor 0x5A5A5A5A) land 0xFFFFFFFF in
  let id = if id = 0 || id = 0xFFFFFFFF then 1 else id in
  Printf.sprintf "0x%08x%08x" checksum id

let zig_build_zig_zon name =
  ".{\n"
  ^ "    .name = ." ^ name ^ ",\n"
  ^ "    .version = \"0.0.0\",\n"
  ^ "    .fingerprint = " ^ zig_fingerprint name ^ ",\n"
  ^ "    .minimum_zig_version = \"0.17.1\",\n"
  ^ "    .dependencies = .{},\n"
  ^ "    .paths = .{\n"
  ^ "        \"build.zig\",\n"
  ^ "        \"build.zig.zon\",\n"
  ^ "        \"src\",\n"
  ^ "    },\n"
  ^ "}\n"

let zig_main_zig name =
  "const std = @import(\"std\");\n\n"
  ^ "pub fn main() void {\n"
  ^ "    std.debug.print(\"hello from " ^ name ^ "\\n\", .{});\n"
  ^ "}\n\n"
  ^ "test \"basic\" {\n"
  ^ "    try std.testing.expect(1 + 1 == 2);\n"
  ^ "}\n"

let zig_init args =
  let name = ref None in
  let json = ref false in
  let minimal = ref false in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.zig_cmd_help "init"); exit 0
    | "--json" :: tl -> json := true; parse tl
    | ("-m" | "--minimal") :: tl -> minimal := true; parse tl
    | "--name" :: v :: tl -> name := Some v; parse tl
    | "--name" :: [] -> zig_fail "option `--name` requires a value"
    | tok :: tl when starts_with ~prefix:"--name=" tok ->
        name := Some (String.sub tok 7 (String.length tok - 7)); parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> zig_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: _ -> zig_fail (Printf.sprintf "unexpected argument `%s`" tok)
  in
  parse args;
  let name =
    match !name with
    | Some n -> n
    | None -> sanitize_module_path (basename (Sys.getcwd ()))
  in
  let wanted = if !minimal then [ "src/main.zig" ] else [ "build.zig"; "build.zig.zon"; "src/main.zig" ] in
  let existing = List.filter (fun f -> is_file f) wanted in
  if existing <> [] then begin
    let msg = Printf.sprintf "file already exists: %s" (List.hd existing) in
    if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
    else Printf.eprintf "x zig init: %s\n" msg;
    exit 1
  end;
  (try
     if not (is_dir "src") then Unix.mkdir "src" 0o755;
     if not !minimal then begin
       write_file "build.zig" (zig_build_zig name);
       write_file "build.zig.zon" (zig_build_zig_zon name)
     end;
     write_file "src/main.zig" (zig_main_zig name)
   with
   | Unix.Unix_error (e, _, _) ->
       fail_io ~cmd:"zig" ("cannot create project files: " ^ Unix.error_message e)
   | Sys_error msg -> fail_io ~cmd:"zig" ("cannot create project files: " ^ msg));
  if !json then
    print_string (json_object [ ("ok", json_bool true); ("name", json_string name); ("files", json_strings wanted) ])
  else Printf.printf "zig init: created %s for `%s`\n" (String.concat ", " wanted) name;
  exit 0

(* ---- zig targets (native) ----------------------------------------------- *)

let zig_archs =
  [ "x86_64"; "x86"; "aarch64"; "arm"; "riscv64"; "riscv32"; "wasm32"; "wasm64";
    "powerpc64"; "powerpc"; "s390x"; "mips64"; "mips"; "loongarch64"; "sparc64";
    "hexagon"; "avr"; "msp430"; "xtensa"; "arc"; "csky"; "ve"; "spirv32"; "spirv64" ]

let zig_oses =
  [ "windows"; "linux"; "macos"; "freebsd"; "netbsd"; "openbsd"; "dragonfly";
    "solaris"; "illumos"; "haiku"; "wasi"; "emscripten"; "freestanding"; "uefi";
    "fuchsia"; "serenity"; "hermit"; "aix"; "plan9"; "hurd"; "rtems"; "nto"; "visionos"; "ios"; "tvos"; "watchos" ]

let zig_abis =
  [ "gnu"; "musl"; "msvc"; "gnueabi"; "gnueabihf"; "musleabi"; "musleabihf";
    "eabi"; "eabihf"; "none"; "android"; "code16"; "gnuabin32"; "gnuabi64";
    "gnux32"; "muslabin32"; "muslabi64"; "ohos"; "simulator"; "softfloat" ]

let zig_targets args =
  let json = ref false in
  List.iter (fun a ->
      if a = "--json" then json := true
      else if a = "-h" || a = "--help" then begin print_string (Xcli_toolchain_help.zig_cmd_help "targets"); exit 0 end
      else if starts_with ~prefix:"-" a then zig_fail (Printf.sprintf "unknown option `%s`" a)
      else zig_fail (Printf.sprintf "unexpected argument `%s`" a)) args;
  if !json then
    print_string
      (json_object
         [ ("ok", json_bool true); ("archs", json_strings zig_archs);
           ("os", json_strings zig_oses); ("abis", json_strings zig_abis);
           ("count", json_int (List.length zig_archs * List.length zig_oses * List.length zig_abis)) ])
  else begin
    Printf.printf "Targets:\n\n  Architectures: %s\n\n  Operating systems: %s\n\n  ABIs: %s\n\n"
      (String.concat ", " zig_archs) (String.concat ", " zig_oses) (String.concat ", " zig_abis);
    Printf.printf "  Total triples: %d\n" (List.length zig_archs * List.length zig_oses * List.length zig_abis)
  end;
  exit 0

(* ---- zig env / zen / version -------------------------------------------- *)

let zig_env args =
  List.iter (fun a ->
      if a = "-h" || a = "--help" then begin print_string (Xcli_toolchain_help.zig_cmd_help "env"); exit 0 end
      else if starts_with ~prefix:"-" a then zig_fail (Printf.sprintf "unknown option `%s`" a)
      else zig_fail (Printf.sprintf "unexpected argument `%s`" a)) args;
  let prog = zig_tool () in
  match which prog with
  | Some _ -> exit (forward_zig "env" [])
  | None ->
      Printf.printf ".{\n    .zig_exe = null,\n    .lib_dir = null,\n    .std_dir = null,\n    .global_cache_dir = null,\n    .version = \"0.17.1\",\n    .target = \"x86_64-windows-gnu\",\n}\n";
      exit 0

let zig_zen_lines =
  [ "Keep it simple.";
    "Simplicity is the ultimate sophistication.";
    "One step at a time.";
    "Make it work, make it right, make it fast.";
    "The best code is no code.";
    "Measure twice, cut once.";
    "Small steps, steady progress.";
    "Clarity beats cleverness.";
    "Done is better than perfect.";
    "Read the error message." ]

let zig_zen args =
  let list = ref false in
  List.iter (fun a ->
      if a = "-h" || a = "--help" then begin print_string (Xcli_toolchain_help.zig_cmd_help "zen"); exit 0 end
      else if a = "--list" then list := true
      else if starts_with ~prefix:"-" a then zig_fail (Printf.sprintf "unknown option `%s`" a)
      else zig_fail (Printf.sprintf "unexpected argument `%s`" a)) args;
  if !list then begin
    List.iter (fun l -> Printf.printf "%s\n" l) zig_zen_lines;
    exit 0
  end;
  let idx = int_of_float (Unix.gettimeofday ()) mod List.length zig_zen_lines in
  Printf.printf "%s\n" (List.nth zig_zen_lines idx);
  exit 0

let zig_version args =
  List.iter (fun a ->
      if a = "-h" || a = "--help" then begin print_string (Xcli_toolchain_help.zig_cmd_help "version"); exit 0 end
      else zig_fail (Printf.sprintf "unexpected argument `%s`" a)) args;
  let prog = zig_tool () in
  match which prog with
  | Some _ -> exit (forward_zig "version" [])
  | None ->
      print_string "0.17.1\n";
      exit 0

let zig_main args =
  match args with
  | [] -> print_string Xcli_toolchain_help.zig_help; exit 0
  | ("-h" | "--help") :: _ -> print_string Xcli_toolchain_help.zig_help; exit 0
  | "help" :: [] -> print_string Xcli_toolchain_help.zig_help; exit 0
  | "help" :: sub :: _ -> print_string (Xcli_toolchain_help.zig_cmd_help sub); exit 0
  | "init" :: rest -> zig_init rest
  | "targets" :: rest -> zig_targets rest
  | "env" :: rest -> zig_env rest
  | "zen" :: rest -> zig_zen rest
  | "version" :: rest -> zig_version rest
  | "build" :: rest ->
      if List.mem "--help" rest || List.mem "-h" rest then begin print_string (Xcli_toolchain_help.zig_cmd_help "build"); exit 0 end;
      if not (is_file "build.zig") then begin
        Printf.eprintf "x zig build: no build.zig found in the current directory (run `x zig init` first)\n";
        exit 1
      end;
      exit (forward_zig "build" rest)
  | sub :: rest -> (
      match sub with
      | "build-exe" | "build-lib" | "build-obj" | "test" | "test-obj" | "run" | "fmt"
      | "cc" | "ar" | "objdump" | "objcopy" | "ranlib" | "ast-check" | "translate-c" ->
          if List.mem "--help" rest || List.mem "-h" rest then begin
            print_string (Xcli_toolchain_help.zig_cmd_help sub);
            exit 0
          end;
          exit (forward_zig sub rest)
      | tok when starts_with ~prefix:"-" tok -> zig_fail (Printf.sprintf "unknown option `%s`" tok)
      | other ->
          zig_fail
            (Printf.sprintf
               "unknown command `%s` (expected build, build-exe, build-lib, build-obj, test, test-obj, run, fmt, init, targets, env, zen, cc, ar, ast-check, translate-c, version, or help)"
               other))
