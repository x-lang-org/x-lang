// X stage1 Round 3 acceptance selftest: default GC = LXR, four-GC switching
// and reclamation pressure, and the pure-X XIR interpreter running complete
// XIR programs identically under all four collectors.
//
// Run from the repository root (module layout via X_STDLIB):
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe \
//       run compiler/stage1/tests/xrt_gc_interp_selftest.x
// or build once and run the exe:
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe build \
//       compiler/stage1/tests/xrt_gc_interp_selftest.x --legacy-c -o tmp/xrt_selftest.exe
//
// The test prints "SELFTEST_OK <checks>" with exit 0 when every check passes,
// or "SELFTEST_FAIL <failed>/<total>" and exits 1.

import errors
import stage1_interp
import stage1_interp_heap
import stage1_interp_format
import stage1_interp_builtins
import stage1_interp_xir_parse
import stage1_xir
import stage1_xrt_gc
import stage1_xrt_gc_facade
import stage1_ast

// ---------------------------------------------------------------- embedded XIR texts

constant XIR_INTERP_SCALAR: string = "constant initialization:\nfunction add(slots=4, params=[t0, t1]):\n  t2 = t0 + t1\n  t3 = t2\n  return t3\n  return\nfunction mul(slots=4, params=[t0, t1]):\n  t2 = t0 * t1\n  t3 = t2\n  return t3\n  return\nfunction is_even(slots=6, params=[t0]):\n  t1 = int 2\n  t2 = t0 % t1\n  t3 = int 0\n  t4 = t2 == t3\n  t5 = t4\n  return t5\n  return\nfunction sign(slots=13, params=[t0]):\n  t1 = int 0\n  t2 = t0 < t1\n  if not t2 jump L0\n  t3 = int 0\n  t4 = int 1\n  t5 = t3 - t4\n  t6 = t5\n  return t6\n  jump L1\nL0:\n  t7 = int 0\n  t8 = t0 == t7\n  if not t8 jump L2\n  t9 = int 0\n  t10 = t9\n  return t10\n  jump L3\nL2:\n  t11 = int 1\n  t12 = t11\n  return t12\nL3:\nL1:\n  return\nfunction count_evens(slots=14, params=[t0]):\n  t1 = int 0\n  t2 = t1\n  t3 = int 0\n  t4 = t3\nL0:\n  t5 = t4 < t0\n  if not t5 jump L1\n  t6 = call is_even(t4)\n  if throw jump L2\n  if not t6 jump L3\n  t7 = t2\n  t8 = int 1\n  t9 = t7 + t8\n  t2 = t9\nL3:\n  t10 = t4\n  t11 = int 1\n  t12 = t10 + t11\n  t4 = t12\n  jump L0\nL1:\n  t13 = t2\n  return t13\n  return\nL2:\n  rethrow\nfunction classify(slots=17, params=[t0]):\n  t1 = int 0\n  t2 = t0 == t1\n  if not t2 jump L3\nL5:\n  t3 = string \"zero\"\n  t4 = t3\n  return t4\n  jump L0\nL3:\n  t5 = int 1\n  t6 = t0 == t5\n  if not t6 jump L7\n  jump L6\nL7:\n  t7 = int 2\n  t8 = t0 == t7\n  if not t8 jump L8\n  jump L6\nL8:\n  t9 = int 3\n  t10 = t0 == t9\n  if not t10 jump L4\nL6:\n  t11 = string \"small\"\n  t12 = t11\n  return t12\n  jump L0\nL4:\nL9:\n  t13 = string \"large\"\n  t14 = t13\n  return t14\n  jump L0\nL1:\n  fail \"no matching branch in \\x60when\\x60\"\nL0:\n  t15 = string \"?\"\n  t16 = t15\n  return t16\n  return\nfunction main(slots=91, params=[]):\n  t0 = int 0\n  t1 = t0\n  t2 = int 1\n  t3 = t2\nL0:\n  t4 = int 1000\n  t5 = t3 <= t4\n  if not t5 jump L1\n  t6 = call mul(t3, t3)\n  if throw jump L2\n  t7 = call add(t1, t6)\n  if throw jump L2\n  t1 = t7\n  t8 = t3\n  t9 = int 1\n  t10 = t8 + t9\n  t3 = t10\n  jump L0\nL1:\n  t11 = string \"squares=\"\n  t12 = string(t1)\n  t13 = t11 + t12\n  t14 = builtin print(t13)\n  t15 = string \"evens=\"\n  t16 = int 100\n  t17 = call count_evens(t16)\n  if throw jump L2\n  t18 = string(t17)\n  t19 = t15 + t18\n  t20 = builtin print(t19)\n  t21 = string \"sign=\"\n  t22 = int 0\n  t23 = int 5\n  t24 = t22 - t23\n  t25 = call sign(t24)\n  if throw jump L2\n  t26 = string(t25)\n  t27 = t21 + t26\n  t28 = string \",\"\n  t29 = t27 + t28\n  t30 = int 0\n  t31 = call sign(t30)\n  if throw jump L2\n  t32 = string(t31)\n  t33 = t29 + t32\n  t34 = string \",\"\n  t35 = t33 + t34\n  t36 = int 7\n  t37 = call sign(t36)\n  if throw jump L2\n  t38 = string(t37)\n  t39 = t35 + t38\n  t40 = builtin print(t39)\n  t41 = int 0\n  t42 = t41\n  t43 = int 0\n  t44 = t43\nL3:\n  t45 = int 64\n  t46 = t44 < t45\n  if not t46 jump L4\n  t47 = int 1\n  t48 = t44 & t47\n  t49 = int 0\n  t50 = t48 != t49\n  if not t50 jump L5\n  t51 = t42\n  t52 = int 1\n  t53 = t51 + t52\n  t42 = t53\nL5:\n  t54 = t44\n  t55 = int 1\n  t56 = t54 + t55\n  t44 = t56\n  jump L3\nL4:\n  t57 = string \"bits=\"\n  t58 = string(t42)\n  t59 = t57 + t58\n  t60 = builtin print(t59)\n  t61 = string \"shifts=\"\n  t62 = int 1\n  t63 = int 10\n  t64 = t62 << t63\n  t65 = string(t64)\n  t66 = t61 + t65\n  t67 = string \",\"\n  t68 = t66 + t67\n  t69 = int 1024\n  t70 = int 3\n  t71 = t69 >> t70\n  t72 = string(t71)\n  t73 = t68 + t72\n  t74 = builtin print(t73)\n  t75 = string \"partial\"\n  t76 = builtin write_string(t75)\n  if throw jump L2\n  t77 = string \"\\n\"\n  t78 = builtin write_string(t77)\n  if throw jump L2\n  t79 = string \"scalar\"\n  t80 = t79\n  t81 = string \"-ok\"\n  t82 = t81\n  t83 = t80 + t82\n  t84 = t83\n  t85 = string \":\"\n  t86 = t84 + t85\n  t87 = t84.length()\n  t88 = string(t87)\n  t89 = t86 + t88\n  t90 = builtin print(t89)\n  return\nL2:\n  rethrow\n"
constant XIR_ARITHMETIC_CORE: string = "constant initialization:\nfunction fib(slots=12, params=[t0]):\n  t1 = int 2\n  t2 = t0 < t1\n  if not t2 jump L0\n  t3 = t0\n  return t3\nL0:\n  t4 = int 1\n  t5 = t0 - t4\n  t6 = call fib(t5)\n  if throw jump L2\n  t7 = int 2\n  t8 = t0 - t7\n  t9 = call fib(t8)\n  if throw jump L2\n  t10 = t6 + t9\n  t11 = t10\n  return t11\n  return\nL2:\n  rethrow\nfunction gcd(slots=9, params=[t0, t1]):\n  t2 = t0\n  t3 = t1\nL0:\n  t4 = int 0\n  t5 = t3 != t4\n  if not t5 jump L1\n  t6 = t2 % t3\n  t7 = t6\n  t2 = t3\n  t3 = t7\n  jump L0\nL1:\n  t8 = t2\n  return t8\n  return\nfunction sum_to(slots=12, params=[t0]):\n  t1 = int 0\n  t2 = t1\n  t3 = int 1\n  t4 = t3\nL0:\n  t5 = t4 <= t0\n  if not t5 jump L1\n  t6 = t2\n  t7 = t6 + t4\n  t2 = t7\n  t8 = t4\n  t9 = int 1\n  t10 = t8 + t9\n  t4 = t10\n  jump L0\nL1:\n  t11 = t2\n  return t11\n  return\nfunction fizzbuzz_code(slots=21, params=[t0]):\n  t1 = int 15\n  t2 = t0 % t1\n  t3 = int 0\n  t4 = t2 == t3\n  if not t4 jump L0\n  t5 = int 0\n  t6 = t5\n  return t6\nL0:\n  t7 = int 3\n  t8 = t0 % t7\n  t9 = int 0\n  t10 = t8 == t9\n  if not t10 jump L2\n  t11 = int 1\n  t12 = t11\n  return t12\nL2:\n  t13 = int 5\n  t14 = t0 % t13\n  t15 = int 0\n  t16 = t14 == t15\n  if not t16 jump L4\n  t17 = int 2\n  t18 = t17\n  return t18\nL4:\n  t19 = int 3\n  t20 = t19\n  return t20\n  return\nfunction collatz_len(slots=20, params=[t0]):\n  t1 = t0\n  t2 = int 0\n  t3 = t2\nL0:\n  t4 = int 1\n  t5 = t1 != t4\n  if not t5 jump L1\n  t6 = int 2\n  t7 = t1 % t6\n  t8 = int 0\n  t9 = t7 == t8\n  if not t9 jump L2\n  t10 = int 2\n  t11 = t1 / t10\n  t1 = t11\n  jump L3\nL2:\n  t12 = int 3\n  t13 = t12 * t1\n  t14 = int 1\n  t15 = t13 + t14\n  t1 = t15\nL3:\n  t16 = t3\n  t17 = int 1\n  t18 = t16 + t17\n  t3 = t18\n  jump L0\nL1:\n  t19 = t3\n  return t19\n  return\nfunction main(slots=121, params=[]):\n  t0 = string \"fib30=\"\n  t1 = int 30\n  t2 = call fib(t1)\n  if throw jump L0\n  t3 = string(t2)\n  t4 = t0 + t3\n  t5 = builtin print(t4)\n  t6 = string \"gcd=\"\n  t7 = int 1071\n  t8 = int 462\n  t9 = call gcd(t7, t8)\n  if throw jump L0\n  t10 = string(t9)\n  t11 = t6 + t10\n  t12 = builtin print(t11)\n  t13 = string \"sum=\"\n  t14 = int 100000\n  t15 = call sum_to(t14)\n  if throw jump L0\n  t16 = string(t15)\n  t17 = t13 + t16\n  t18 = builtin print(t17)\n  t19 = int 0\n  t20 = int 1\n  t21 = int 2\n  t22 = int 3\n  t23 = [t19, t20, t21, t22]\n  t24 = t23\n  t25 = int 1\n  t26 = t25\nL1:\n  t27 = int 600\n  t28 = t26 <= t27\n  if not t28 jump L2\n  t29 = call fizzbuzz_code(t26)\n  if throw jump L0\n  t30 = t29\n  t31 = list[t24] t30\n  t32 = int 1\n  t33 = t31 + t32\n  list[t24][t30] = t33\n  t34 = t26\n  t35 = int 1\n  t36 = t34 + t35\n  t26 = t36\n  jump L1\nL2:\n  t37 = string \"fb=\"\n  t38 = int 0\n  t39 = list[t24] t38\n  t40 = string(t39)\n  t41 = t37 + t40\n  t42 = string \",\"\n  t43 = t41 + t42\n  t44 = int 1\n  t45 = list[t24] t44\n  t46 = string(t45)\n  t47 = t43 + t46\n  t48 = string \",\"\n  t49 = t47 + t48\n  t50 = int 2\n  t51 = list[t24] t50\n  t52 = string(t51)\n  t53 = t49 + t52\n  t54 = string \",\"\n  t55 = t53 + t54\n  t56 = int 3\n  t57 = list[t24] t56\n  t58 = string(t57)\n  t59 = t55 + t58\n  t60 = builtin print(t59)\n  t61 = int 0\n  t62 = t61\n  t63 = int 1\n  t64 = t63\nL3:\n  t65 = int 10000\n  t66 = t64 <= t65\n  if not t66 jump L4\n  t67 = call collatz_len(t64)\n  if throw jump L0\n  t68 = t67\n  t69 = t68 > t62\n  if not t69 jump L5\n  t62 = t68\nL5:\n  t70 = t64\n  t71 = int 1\n  t72 = t70 + t71\n  t64 = t72\n  jump L3\nL4:\n  t73 = string \"collatz_peak=\"\n  t74 = string(t62)\n  t75 = t73 + t74\n  t76 = builtin print(t75)\n  t77 = string \"selfhost-x-acceptance 0123456789\"\n  t78 = t77\n  t79 = string \"slice=\"\n  t80 = int 9\n  t81 = int 12\n  t82 = t78[from t80 until t81]\n  t83 = t79 + t82\n  t84 = string \"|\"\n  t85 = t83 + t84\n  t86 = int 25\n  t87 = int 28\n  t88 = t78[from t86 through t87]\n  t89 = t85 + t88\n  t90 = builtin print(t89)\n  t91 = string \"len=\"\n  t92 = t78.length()\n  t93 = string(t92)\n  t94 = t91 + t93\n  t95 = builtin print(t94)\n  t96 = char 65\n  t97 = t96 as integer\n  t98 = t97\n  t99 = int 2\n  t100 = t98 + t99\n  t101 = t100 as character\n  t102 = t101\n  t103 = string \"char=\"\n  t104 = string(t98)\n  t105 = t103 + t104\n  t106 = string \":\"\n  t107 = t105 + t106\n  t108 = string(t102)\n  t109 = t107 + t108\n  t110 = builtin print(t109)\n  t111 = string \"bool=\"\n  t112 = true\n  t113 = string(t112)\n  t114 = t111 + t113\n  t115 = string \"/\"\n  t116 = t114 + t115\n  t117 = false\n  t118 = string(t117)\n  t119 = t116 + t118\n  t120 = builtin print(t119)\n  return\nL0:\n  rethrow\n"
constant XIR_CLI_HELLO: string = "constant initialization:\nfunction greet(slots=6, params=[t0]):\n  t1 = string \"hello, \"\n  t2 = t1 + t0\n  t3 = string \"!\"\n  t4 = t2 + t3\n  t5 = t4\n  return t5\n  return\nfunction main(slots=48, params=[]):\n  t0 = string \"selfhost\"\n  t1 = call greet(t0)\n  if throw jump L0\n  t2 = builtin print(t1)\n  t3 = int 3\n  t4 = int 1\n  t5 = int 4\n  t6 = int 1\n  t7 = int 5\n  t8 = int 9\n  t9 = int 2\n  t10 = int 6\n  t11 = [t3, t4, t5, t6, t7, t8, t9, t10]\n  t12 = t11\n  t13 = int 0\n  t14 = t13\n  t15 = iterator(t12)\nL1:\n  t16 = iterate t15 -> t17, t18\n  if not t16 jump L2\n  t19 = t14\n  t20 = t19 + t18\n  t14 = t20\n  jump L1\nL2:\n  t21 = string \"sum=\"\n  t22 = string(t14)\n  t23 = t21 + t22\n  t24 = builtin print(t23)\n  t25 = {{}}\n  t26 = t25\n  t27 = string \"a\"\n  t28 = string \"b\"\n  t29 = string \"a\"\n  t30 = string \"c\"\n  t31 = string \"a\"\n  t32 = [t27, t28, t29, t30, t31]\n  t33 = iterator(t32)\nL3:\n  t34 = iterate t33 -> t35, t36\n  if not t34 jump L4\n  t37 = t36 in t26\n  if not t37 jump L5\n  t38 = t26[t36]\n  t39 = int 1\n  t40 = t38 + t39\n  t26[t36] = t40\n  jump L6\nL5:\n  t41 = int 1\n  t26[t36] = t41\nL6:\n  jump L3\nL4:\n  t42 = string \"a=\"\n  t43 = string \"a\"\n  t44 = t26[t43]\n  t45 = string(t44)\n  t46 = t42 + t45\n  t47 = builtin print(t46)\n  return\nL0:\n  rethrow\n"
constant XIR_SEED_MODULE: string = "record Point #0\nchoice Shape #1\n  variant circle #0\n  variant rect #1\n  variant dot #2\nconstant initialization:\nfunction area(slots=20, params=[t0]):\n  t2 = choice?#1.0(t0)\n  if not t2 jump L3\n  t3 = field(t0, 0)\n  t1 = t3\nL5:\n  t4 = int 3\n  t5 = t4 * t1\n  t6 = t5 * t1\n  t7 = t6\n  return t7\n  jump L0\nL3:\n  t10 = choice?#1.1(t0)\n  if not t10 jump L4\n  t11 = field(t0, 0)\n  t8 = t11\n  t12 = field(t0, 1)\n  t9 = t12\nL6:\n  t13 = t8 * t9\n  t14 = t13\n  return t14\n  jump L0\nL4:\n  t15 = choice?#1.2(t0)\n  if not t15 jump L1\nL7:\n  t16 = int 0\n  t17 = t16\n  return t17\n  jump L0\nL1:\n  fail \"no matching branch in \\x60when\\x60\"\nL0:\n  t18 = int 0\n  t19 = t18\n  return t19\n  return\nfunction make_adder(slots=3, params=[t0]):\n  t1 = closure $anon_0[t0]\n  t2 = t1\n  return t2\n  return\nfunction main(slots=151, params=[]):\n  t0 = int 2\n  t1 = int 3\n  t2 = record#0(t0, t1)\n  t3 = t2\n  t4 = typed_field(t3, x, record#0, 0)\n  t5 = int 4\n  t6 = t4 + t5\n  typed_field(t3, x, record#0, 0) = t6\n  t7 = string \"point=\"\n  t8 = call Point#sum(t3)\n  if throw jump L0\n  t9 = string(t8)\n  t10 = t7 + t9\n  t11 = builtin print(t10)\n  t12 = int 2\n  t13 = choice#1.0(t12)\n  t14 = int 3\n  t15 = int 5\n  t16 = choice#1.1(t14, t15)\n  t17 = choice#1.2()\n  t18 = [t13, t16, t17]\n  t19 = t18\n  t20 = int 0\n  t21 = t20\n  t22 = iterator(t19)\nL1:\n  t23 = iterate t22 -> t24, t25\n  if not t23 jump L2\n  t26 = t21\n  t27 = call area(t25)\n  if throw jump L0\n  t28 = t26 + t27\n  t21 = t28\n  jump L1\nL2:\n  t29 = string \"areas=\"\n  t30 = string(t21)\n  t31 = t29 + t30\n  t32 = builtin print(t31)\n  t33 = int 10\n  t34 = call make_adder(t33)\n  if throw jump L0\n  t35 = t34\n  t36 = string \"closure=\"\n  t37 = int 5\n  t38 = call_closure t35(t37)\n  if throw jump L0\n  t39 = string(t38)\n  t40 = t36 + t39\n  t41 = builtin print(t40)\n  t42 = builtin new_string_builder()\n  if throw jump L0\n  t43 = t42\n  t44 = int 0\n  t45 = t44\nL3:\n  t46 = int 5\n  t47 = t45 < t46\n  if not t47 jump L4\n  t48 = char 97\n  t49 = t48 as integer\n  t50 = t49 + t45\n  t51 = t50 as character\n  t52 = builder_append_char t43 t51\n  t53 = t43.append_integer(t45)\n  t54 = t45\n  t55 = int 1\n  t56 = t54 + t55\n  t45 = t56\n  jump L3\nL4:\n  t57 = string \"builder=\"\n  t58 = builder_to_string t43\n  t59 = t57 + t58\n  t60 = string \":\"\n  t61 = t59 + t60\n  t62 = builder_to_string t43\n  t63 = t62.length()\n  t64 = string(t63)\n  t65 = t61 + t64\n  t66 = builtin print(t65)\n  t67 = {{}}\n  t68 = t67\n  t69 = string \"red\"\n  t70 = string \"green\"\n  t71 = string \"red\"\n  t72 = string \"blue\"\n  t73 = string \"green\"\n  t74 = string \"red\"\n  t75 = [t69, t70, t71, t72, t73, t74]\n  t76 = iterator(t75)\nL5:\n  t77 = iterate t76 -> t78, t79\n  if not t77 jump L6\n  t80 = t79 in t68\n  if not t80 jump L7\n  t81 = t68[t79]\n  t82 = int 1\n  t83 = t81 + t82\n  t68[t79] = t83\n  jump L8\nL7:\n  t84 = int 1\n  t68[t79] = t84\nL8:\n  jump L5\nL6:\n  t85 = string \"map=\"\n  t86 = string \"red\"\n  t87 = t68[t86]\n  t88 = string(t87)\n  t89 = t85 + t88\n  t90 = string \",\"\n  t91 = t89 + t90\n  t92 = string \"green\"\n  t93 = t68[t92]\n  t94 = string(t93)\n  t95 = t91 + t94\n  t96 = string \",\"\n  t97 = t95 + t96\n  t98 = string \"blue\"\n  t99 = t68[t98]\n  t100 = string(t99)\n  t101 = t97 + t100\n  t102 = builtin print(t101)\n  t103 = int 5\n  t104 = int 3\n  t105 = int 8\n  t106 = int 1\n  t107 = int 9\n  t108 = int 2\n  t109 = [t103, t104, t105, t106, t107, t108]\n  t110 = t109\n  t111 = list_length t110\n  t112 = t111\n  t113 = int 0\n  t114 = t113\nL9:\n  t115 = t114 < t112\n  if not t115 jump L10\n  t116 = int 0\n  t117 = t116\nL11:\n  t118 = int 1\n  t119 = t112 - t118\n  t120 = t119 - t114\n  t121 = t117 < t120\n  if not t121 jump L12\n  t122 = list[t110] t117\n  t123 = int 1\n  t124 = t117 + t123\n  t125 = list[t110] t124\n  t126 = t122 > t125\n  if not t126 jump L13\n  t127 = list[t110] t117\n  t128 = t127\n  t129 = int 1\n  t130 = t117 + t129\n  t131 = list[t110] t130\n  list[t110][t117] = t131\n  t132 = int 1\n  t133 = t117 + t132\n  list[t110][t133] = t128\nL13:\n  t134 = t117\n  t135 = int 1\n  t136 = t134 + t135\n  t117 = t136\n  jump L11\nL12:\n  t137 = t114\n  t138 = int 1\n  t139 = t137 + t138\n  t114 = t139\n  jump L9\nL10:\n  t140 = string \"\"\n  t141 = t140\n  t142 = iterator(t110)\nL15:\n  t143 = iterate t142 -> t144, t145\n  if not t143 jump L16\n  t146 = string(t145)\n  t147 = t141 + t146\n  t141 = t147\n  jump L15\nL16:\n  t148 = string \"sorted=\"\n  t149 = t148 + t141\n  t150 = builtin print(t149)\n  return\nL0:\n  rethrow\nfunction Point#sum(slots=5, params=[t0]):\n  t1 = typed_field(t0, x, record#0, 0)\n  t2 = typed_field(t0, y, record#0, 1)\n  t3 = t1 + t2\n  t4 = t3\n  return t4\n  return\nfunction $anon_0(slots=4, params=[t0, t1]):\n  t2 = t0 + t1\n  t3 = t2\n  return t3\n  return\n"
constant XIR_EXIT_CODE: string = "constant initialization:\nfunction main(slots=8, params=[]):\n  t0 = string \"exit-fixture:before-exit\"\n  t1 = builtin print(t0)\n  t2 = string \"exit-fixture:no-newline\"\n  t3 = builtin write_string(t2)\n  if throw jump L0\n  t4 = int 7\n  t5 = builtin exit_program(t4)\n  if throw jump L0\n  t6 = string \"exit-fixture:unreachable\"\n  t7 = builtin print(t6)\n  return\nL0:\n  rethrow\n"
constant XIR_INTERP_TRAP: string = "constant initialization:\nfunction divide(slots=4, params=[t0, t1]):\n  t2 = t0 / t1\n  t3 = t2\n  return t3\n  return\nfunction main(slots=12, params=[]):\n  t0 = string \"trap-fixture:before\"\n  t1 = builtin print(t0)\n  t2 = int 1\n  t3 = int 0\n  t4 = builtin argument_integer(t2, t3)\n  if throw jump L0\n  t5 = t4\n  t6 = int 100\n  t7 = call divide(t6, t5)\n  if throw jump L0\n  t8 = string(t7)\n  t9 = builtin print(t8)\n  t10 = string \"trap-fixture:unreachable\"\n  t11 = builtin print(t10)\n  return\nL0:\n  rethrow\n"
constant XIR_EXCEPTION: string = "record Box #0\nconstant initialization:\nfunction risky(slots=8, params=[t0]):\n  t1 = int 0\n  t2 = t0 == t1\n  if not t2 jump L0\n  t3 = int 42\n  t4 = record#0(t3)\n  throw t4\nL0:\n  t5 = int 100\n  t6 = t5 / t0\n  t7 = t6\n  return t7\n  return\nfunction main(slots=58, params=[]):\n  t0 = int 0\n  t1 = call risky(t0)\n  if throw jump L0\n  t2 = t1\n  t3 = string(t2)\n  t4 = builtin print(t3)\n  jump L1\nL0:\n  t5 = get_thrown\n  t6 = t5 is record#0\n  if not t6 jump L5\n  clear_throw\n  t7 = t5\n  t8 = t7\n  t9 = string \"caught \"\n  t10 = typed_field(t8, v, record#0, 0)\n  t11 = string(t10)\n  t12 = t9 + t11\n  t13 = builtin print(t12)\n  jump L1\nL5:\n  jump L4\nL1:\n  t14 = string \"finally\"\n  t15 = builtin print(t14)\n  jump L2\nL4:\n  t16 = get_thrown\n  clear_throw\n  t17 = string \"finally\"\n  t18 = builtin print(t17)\n  set_throw t16\n  rethrow\nL2:\n  t19 = int 0\n  t20 = box(t19)\n  t21 = int 0\n  t22 = int 5\n  t23 = t21\nL6:\n  t24 = t23 < t22\n  if not t24 jump L8\n  t25 = box_get(t20)\n  t26 = t25 + t23\n  box_set(t20, t26)\nL7:\n  t27 = int 1\n  t28 = t23 + t27\n  t23 = t28\n  jump L6\nL8:\n  t29 = closure $anon_0[t20]\n  t30 = t29\n  t31 = int 1\n  t32 = call_closure t30(t31)\n  if throw jump L9\n  t33 = string(t32)\n  t34 = builtin print(t33)\n  t35 = {{}}\n  t36 = box(t35)\n  t37 = box_get(t36)\n  t38 = string \"k\"\n  t39 = int 3\n  t37[t38] = t39\n  t40 = box_get(t36)\n  t41 = string \"k\"\n  t42 = t40[t41]\n  t43 = string(t42)\n  t44 = string \"k\"\n  t45 = box_get(t36)\n  t46 = t44 in t45\n  t47 = string(t46)\n  t48 = t43 + t47\n  t49 = builtin print(t48)\n  t50 = int 7\n  t51 = t50\n  t52 = closure $anon_1[t51]\n  t53 = t52\n  t54 = int 6\n  t55 = call_closure t53(t54)\n  if throw jump L9\n  t56 = string(t55)\n  t57 = builtin print(t56)\n  return\nL9:\n  rethrow\nfunction $anon_0(slots=5, params=[t0, t1]):\n  t2 = box_get(t0)\n  t3 = t1 + t2\n  t4 = t3\n  return t4\n  return\nfunction $anon_1(slots=4, params=[t0, t1]):\n  t2 = t1 * t0\n  t3 = t2\n  return t3\n  return\n"
constant XIR_ARRAY_STRING: string = "constant initialization:\nfunction join_all(slots=18, params=[t0, t1]):\n  t2 = builtin new_string_builder()\n  if throw jump L0\n  t3 = t2\n  t4 = int 0\n  t5 = t4\nL1:\n  t6 = list_length t0\n  t7 = t5 < t6\n  if not t7 jump L2\n  t8 = int 0\n  t9 = t5 > t8\n  if not t9 jump L3\n  t10 = t3.append(t1)\nL3:\n  t11 = list[t0] t5\n  t12 = t3.append(t11)\n  t13 = t5\n  t14 = int 1\n  t15 = t13 + t14\n  t5 = t15\n  jump L1\nL2:\n  t16 = builder_to_string t3\n  t17 = t16\n  return t17\n  return\nL0:\n  rethrow\nfunction sum_list(slots=10, params=[t0]):\n  t1 = int 0\n  t2 = t1\n  t3 = iterator(t0)\nL0:\n  t4 = iterate t3 -> t5, t6\n  if not t4 jump L1\n  t7 = t2\n  t8 = t7 + t6\n  t2 = t8\n  jump L0\nL1:\n  t9 = t2\n  return t9\n  return\nfunction main(slots=215, params=[]):\n  t0 = int 3\n  t1 = int 1\n  t2 = int 4\n  t3 = int 1\n  t4 = int 5\n  t5 = int 9\n  t6 = int 2\n  t7 = int 6\n  t8 = [t0, t1, t2, t3, t4, t5, t6, t7]\n  t9 = t8\n  t10 = int 7\n  t11 = t9.push(t10)\n  t12 = string \"sum=\"\n  t13 = call sum_list(t9)\n  if throw jump L0\n  t14 = string(t13)\n  t15 = t12 + t14\n  t16 = builtin print(t15)\n  t17 = t9.pop()\n  t18 = t17\n  t19 = string \"len=\"\n  t20 = list_length t9\n  t21 = string(t20)\n  t22 = t19 + t21\n  t23 = string \" pop=\"\n  t24 = t22 + t23\n  t25 = string(t18)\n  t26 = t24 + t25\n  t27 = string \" after=\"\n  t28 = t26 + t27\n  t29 = list_length t9\n  t30 = string(t29)\n  t31 = t28 + t30\n  t32 = builtin print(t31)\n  t33 = string \"abc\\195\\169\\228\\184\\173\"\n  t34 = t33\n  t35 = string \"chars=\"\n  t36 = t34.length()\n  t37 = string(t36)\n  t38 = t35 + t37\n  t39 = string \" idx=\"\n  t40 = t38 + t39\n  t41 = int 1\n  t42 = string[t34] t41\n  t43 = string(t42)\n  t44 = t40 + t43\n  t45 = string \" utf8=\"\n  t46 = t44 + t45\n  t47 = int 3\n  t48 = string[t34] t47\n  t49 = string(t48)\n  t50 = t46 + t49\n  t51 = builtin print(t50)\n  t52 = string \"slice=\"\n  t53 = int 1\n  t54 = int 4\n  t55 = t34[from t53 until t54]\n  t56 = t52 + t55\n  t57 = string \"|\"\n  t58 = t56 + t57\n  t59 = int 3\n  t60 = int 4\n  t61 = t34[from t59 through t60]\n  t62 = t58 + t61\n  t63 = builtin print(t62)\n  t64 = string \"concat=\"\n  t65 = string \"ab\"\n  t66 = string \"cd\"\n  t67 = t65 + t66\n  t68 = t64 + t67\n  t69 = string \" in=\"\n  t70 = t68 + t69\n  t71 = string \"cd\"\n  t72 = string \"abcd\"\n  t73 = t71 in t72\n  t74 = string(t73)\n  t75 = t70 + t74\n  t76 = int 3\n  t77 = t76 in t9\n  t78 = string(t77)\n  t79 = t75 + t78\n  t80 = builtin print(t79)\n  t81 = builtin new_string_builder()\n  if throw jump L0\n  t82 = t81\n  t83 = string \"x=\"\n  t84 = t82.append(t83)\n  t85 = int 42\n  t86 = t82.append_integer(t85)\n  t87 = char 33\n  t88 = builder_append_char t82 t87\n  t89 = string \" tail\"\n  t90 = t82.append(t89)\n  t91 = string \"builder=\"\n  t92 = builder_to_string t82\n  t93 = t91 + t92\n  t94 = string \"|\"\n  t95 = t93 + t94\n  t96 = t82.length()\n  t97 = string(t96)\n  t98 = t95 + t97\n  t99 = builtin print(t98)\n  t100 = {{}}\n  t101 = t100\n  t102 = string \"a\"\n  t103 = int 1\n  t101[t102] = t103\n  t104 = string \"b\"\n  t105 = int 2\n  t101[t104] = t105\n  t106 = t101.keys()\n  t107 = t106\n  t108 = string \"keys=\"\n  t109 = t107.length()\n  t110 = string(t109)\n  t111 = t108 + t110\n  t112 = string \" has=\"\n  t113 = t111 + t112\n  t114 = string \"a\"\n  t115 = t114 in t101\n  t116 = string(t115)\n  t117 = t113 + t116\n  t118 = string \"z\"\n  t119 = t118 in t101\n  t120 = string(t119)\n  t121 = t117 + t120\n  t122 = string \" val=\"\n  t123 = t121 + t122\n  t124 = string \"b\"\n  t125 = t101[t124]\n  t126 = string(t125)\n  t127 = t123 + t126\n  t128 = builtin print(t127)\n  t129 = int 10\n  t130 = string \"mid\"\n  t131 = float 0x400c000000000000\n  t132 = (t129, t130, t131)\n  t133 = t132\n  t134 = t133.0\n  t135 = t134\n  t136 = t133.1\n  t137 = t136\n  t138 = t133.2\n  t139 = t138\n  t140 = string \"tuple=\"\n  t141 = string(t135)\n  t142 = t140 + t141\n  t143 = string \",\"\n  t144 = t142 + t143\n  t145 = string(t137)\n  t146 = t144 + t145\n  t147 = string \",\"\n  t148 = t146 + t147\n  t149 = string(t139)\n  t150 = t148 + t149\n  t151 = builtin print(t150)\n  t152 = int 1\n  t153 = int 4\n  t154 = range t152 until t153\n  t155 = t154\n  t156 = int 0\n  t157 = t156\n  t158 = iterator(t155)\nL1:\n  t159 = iterate t158 -> t160, t161\n  if not t159 jump L2\n  t162 = t157\n  t163 = t162 + t161\n  t157 = t163\n  jump L1\nL2:\n  t164 = string \"until=\"\n  t165 = string(t157)\n  t166 = t164 + t165\n  t167 = builtin print(t166)\n  t168 = int 1\n  t169 = int 4\n  t170 = range t168 through t169\n  t171 = t170\n  t172 = int 0\n  t173 = t172\n  t174 = iterator(t171)\nL3:\n  t175 = iterate t174 -> t176, t177\n  if not t175 jump L4\n  t178 = t173\n  t179 = t178 + t177\n  t173 = t179\n  jump L3\nL4:\n  t180 = string \"through=\"\n  t181 = string(t173)\n  t182 = t180 + t181\n  t183 = string \" in_until=\"\n  t184 = t182 + t183\n  t185 = int 3\n  t186 = t185 in t155\n  t187 = string(t186)\n  t188 = t184 + t187\n  t189 = int 4\n  t190 = t189 in t155\n  t191 = string(t190)\n  t192 = t188 + t191\n  t193 = int 4\n  t194 = t193 in t171\n  t195 = string(t194)\n  t196 = t192 + t195\n  t197 = builtin print(t196)\n  t198 = string \"slice_list=\"\n  t199 = int 2\n  t200 = int 5\n  t201 = t9[from t199 until t200]\n  t202 = list_length t201\n  t203 = string(t202)\n  t204 = t198 + t203\n  t205 = builtin print(t204)\n  t206 = string \"join=\"\n  t207 = string \"a\"\n  t208 = string \"b\"\n  t209 = string \"c\"\n  t210 = [t207, t208, t209]\n  t211 = string \"-\"\n  t212 = call join_all(t210, t211)\n  if throw jump L0\n  t213 = t206 + t212\n  t214 = builtin print(t213)\n  return\nL0:\n  rethrow\n"
constant XIR_GC_PRESSURE: string = "function main(slots=14, params=[]):\n  t0 = int 0\n  t1 = int 0\nL0:\n  t2 = int 800\n  t3 = t1 < t2\n  if not t3 jump L1\n  t4 = int 1\n  t5 = [t4]\n  t6 = int 2\n  t7 = [t6, t6]\n  t8 = t1\n  t9 = int 1\n  t10 = t8 + t9\n  t1 = t10\n  jump L0\nL1:\n  t11 = string \"pressure-ok\"\n  t12 = builtin print(t11)\n  return\n"

record Tally {
    t_total: integer,
    t_failed: integer,
}

function expect(mutable tally: Tally, cond: boolean, label: string) {
    tally.t_total += 1
    if not cond then {
        tally.t_failed += 1
        print("CHECK_FAIL " + label)
    }
}

function expect_equal_text(mutable tally: Tally, actual: string, expected: string, label: string) {
    if actual == expected then {
        expect(tally, true, label)
    } else {
        expect(tally, false, label + " (got [" + actual + "] expected [" + expected + "])")
    }
}

// ---------------------------------------------------------------- default GC

function check_default_gc(mutable tally: Tally) {
    print("DEFAULT_GC=" + stage1_interp.interp_default_gc_name())
    expect_equal_text(tally, stage1_interp.interp_default_gc_name(), "lxr", "interp_default_gc_name()=lxr")
    let dk = stage1_xrt_gc.default_kind()
    expect_equal_text(tally, stage1_xrt_gc.kind_name(dk), "lxr", "stage1_xrt_gc.default_kind()=lxr")
    when stage1_xrt_gc.kind_resolve("") is {
        Result.ok(value: k) => { expect_equal_text(tally, stage1_xrt_gc.kind_name(k), "lxr", "kind_resolve('')=lxr") }
        Result.error(problem: e) => { expect(tally, false, "kind_resolve('') failed: " + e.message) }
    }
    when stage1_xrt_gc.kind_resolve("default") is {
        Result.ok(value: k) => { expect_equal_text(tally, stage1_xrt_gc.kind_name(k), "lxr", "kind_resolve('default')=lxr") }
        Result.error(problem: e) => { expect(tally, false, "kind_resolve('default') failed: " + e.message) }
    }
    when stage1_xrt_gc.kind_resolve("definitely-not-a-gc") is {
        Result.ok(value: _) => { expect(tally, false, "unknown GC name accepted") }
        Result.error(problem: _) => { expect(tally, true, "unknown GC name rejected") }
    }
    when stage1_xrt_gc_facade.create_with_name("") is {
        Result.ok(value: f) => {
            expect_equal_text(tally, stage1_xrt_gc_facade.active_name(f), "lxr", "facade('')=lxr")
        }
        Result.error(problem: e) => { expect(tally, false, "facade('') failed: " + e.message) }
    }
    when stage1_xrt_gc_facade.create_with_name("default") is {
        Result.ok(value: f) => {
            expect_equal_text(tally, stage1_xrt_gc_facade.active_name(f), "lxr", "facade('default')=lxr")
        }
        Result.error(problem: e) => { expect(tally, false, "facade('default') failed: " + e.message) }
    }
    for kind_name in ["lxr", "zgc", "greentea", "datas"] {
        when stage1_interp.interp_active_gc_name(kind_name) is {
            Result.ok(value: active) => {
                expect_equal_text(tally, active, kind_name, "interp_active_gc_name(" + kind_name + ")")
            }
            Result.error(problem: e) => { expect(tally, false, "interp_active_gc_name(" + kind_name + ") failed: " + e.message) }
        }
    }
    // Default (empty) GC name in interp_exec_program selects LXR.
    when stage1_interp_xir_parse.parse(XIR_CLI_HELLO) is {
        Result.ok(value: prog) => {
            let out = stage1_interp.interp_run_capture(prog, "", [])
            expect_equal_text(tally, out.ro_gc_name, "lxr", "empty gc name -> lxr")
            expect(tally, out.ro_ok, "empty gc name run ok")
        }
        Result.error(problem: e) => { expect(tally, false, "parse cli_hello: " + e) }
    }
}

// ---------------------------------------------------------------- four-GC node graph stress

function stress_graph(mutable tally: Tally, kind_name: string, nodes: integer) {
    when stage1_xrt_gc_facade.create_with_name(kind_name) is {
        Result.ok(value: facade0) => {
            let mutable facade = facade0
            let mutable handles: [integer] = []
            let mutable i = 0
            let mutable alloc_ok = true
            while i < nodes and alloc_ok {
                when stage1_xrt_gc_facade.alloc_refs(facade, 4) is {
                    Result.ok(value: id) => {
                        when stage1_xrt_gc_facade.handle_create(facade, id) is {
                            Result.ok(value: h) => {
                                handles.push(h)
                                // Root immediately so a hidden datas budget
                                // collection during the allocation loop cannot
                                // reclaim earlier nodes.
                                when stage1_xrt_gc_facade.root_add(facade, id) is {
                                    Result.ok(value: _) => { }
                                    Result.error(problem: _) => { alloc_ok = false }
                                }
                            }
                            Result.error(problem: _) => { alloc_ok = false }
                        }
                    }
                    Result.error(problem: _) => { alloc_ok = false }
                }
                i += 1
            }
            expect(tally, alloc_ok and handles.length() == nodes, kind_name + ": allocated " + string(nodes) + " nodes (got " + string(handles.length()) + ")")
            if handles.length() != nodes then {
                return
            }
            // Resolve handles to current object ids (datas may renumber while allocating).
            let mutable ids = stage1_xrt_gc_facade.resolve_handles(facade, handles)
            let mutable link_ok = true
            i = 0
            while i < nodes {
                let next = (i + 1) % nodes
                when stage1_xrt_gc_facade.set_ref(facade, ids[i], 0, ids[next]) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: _) => { link_ok = false }
                }
                if i >= 4 and i + 7 < nodes then {
                    when stage1_xrt_gc_facade.set_ref(facade, ids[i], 1, ids[i + 7]) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: _) => { link_ok = false }
                    }
                }
                i += 1
            }
            expect(tally, link_ok, kind_name + ": linked cyclic graph")
            let mutable roots_ok = stage1_xrt_gc_facade.stats(facade).fs_roots >= nodes
            expect(tally, roots_ok, kind_name + ": roots registered")
            let before = stage1_xrt_gc_facade.stats(facade)
            stage1_xrt_gc_facade.root_clear(facade)
            i = 0
            while i < 4 {
                when stage1_xrt_gc_facade.root_add(facade, ids[i]) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: _) => { roots_ok = false }
                }
                i += 1
            }
            // Break the back-edge from node 3 to node 4 so nodes 4.. are only
            // reachable from their own (unrooted) cycles.
            let r_cut = stage1_xrt_gc_facade.set_ref(facade, ids[3], 0, ids[0])
            let r_cut2 = stage1_xrt_gc_facade.set_ref(facade, ids[3], 1, -1)
            when stage1_xrt_gc_facade.collect_full(facade) is {
                Result.ok(value: col) => {
                    let after = stage1_xrt_gc_facade.stats(facade)
                    let resolved = stage1_xrt_gc_facade.resolve_handles(facade, handles)
                    let mutable alive_count = 0
                    let mutable ri = 0
                    while ri < resolved.length() {
                        if resolved[ri] >= 0 and stage1_xrt_gc_facade.is_live(facade, resolved[ri]) then {
                            alive_count += 1
                        }
                        ri += 1
                    }
                    print("STRESS_GC " + kind_name + " nodes=" + string(nodes) + " before_live=" + string(before.fs_live_objects) + " after_live=" + string(after.fs_live_objects) + " reclaimed=" + string(col.col_reclaimed_objects) + " before_bytes=" + string(before.fs_live_bytes) + " after_bytes=" + string(after.fs_live_bytes) + " survivors=" + string(alive_count))
                    expect(tally, alive_count == 4, kind_name + ": exactly 4 rooted-cycle objects survive (got " + string(alive_count) + ")")
                    // Rooted-cycle survivors keep live ids reachable through handles.
                    let s0 = resolved[0]
                    let s1 = resolved[1]
                    let s2 = resolved[2]
                    let s3 = resolved[3]
                    let survivors_ok = s0 >= 0 and s1 >= 0 and s2 >= 0 and s3 >= 0 and stage1_xrt_gc_facade.is_live(facade, s0) and stage1_xrt_gc_facade.is_live(facade, s1) and stage1_xrt_gc_facade.is_live(facade, s2) and stage1_xrt_gc_facade.is_live(facade, s3)
                    expect(tally, survivors_ok, kind_name + ": rooted cycle survives collection")
                    let dead_count = stage1_xrt_gc_facade.stats(facade).fs_reclaimed_objects
                    expect(tally, after.fs_live_objects < before.fs_live_objects, kind_name + ": live objects dropped (" + string(before.fs_live_objects) + " -> " + string(after.fs_live_objects) + ")")
                    expect(tally, col.col_reclaimed_objects > 0 or dead_count > 0, kind_name + ": reclaimed " + string(col.col_reclaimed_objects) + " objects (stats reclaimed=" + string(dead_count) + ")")
                    expect(tally, after.fs_live_bytes < before.fs_live_bytes, kind_name + ": live bytes dropped (" + string(before.fs_live_bytes) + " -> " + string(after.fs_live_bytes) + ")")
                }
                Result.error(problem: e) => { expect(tally, false, kind_name + ": collect_full failed: " + e.message) }
            }
            when stage1_xrt_gc_facade.alloc_refs(facade, 2) is {
                Result.ok(value: extra0) => {
                    when stage1_xrt_gc_facade.handle_create(facade, extra0) is {
                        Result.ok(value: extra_h) => {
                            let mutable extra_ids = stage1_xrt_gc_facade.resolve_handles(facade, handles)
                            let extra = stage1_xrt_gc_facade.resolve_handles(facade, [extra_h])[0]
                            let r_add = stage1_xrt_gc_facade.root_add(facade, extra)
                            let r_edge = stage1_xrt_gc_facade.set_ref(facade, extra, 0, extra_ids[0])
                            when stage1_xrt_gc_facade.collect_full(facade) is {
                                Result.ok(value: _) => {
                                    let after2 = stage1_xrt_gc_facade.resolve_handles(facade, handles)
                                    let extra2 = stage1_xrt_gc_facade.resolve_handles(facade, [extra_h])[0]
                                    expect(tally, extra2 >= 0 and stage1_xrt_gc_facade.is_live(facade, extra2), kind_name + ": extra object survives while rooted")
                                    expect(tally, after2[0] >= 0 and stage1_xrt_gc_facade.is_live(facade, after2[0]), kind_name + ": root 0 survives second collection")
                                }
                                Result.error(problem: e) => { expect(tally, false, kind_name + ": second collect failed: " + e.message) }
                            }
                        }
                        Result.error(problem: e) => { expect(tally, false, kind_name + ": extra handle failed: " + e.message) }
                    }
                }
                Result.error(problem: e) => { expect(tally, false, kind_name + ": realloc after collect failed: " + e.message) }
            }
            when stage1_xrt_gc_facade.verify(facade) is {
                Result.ok(value: _) => { expect(tally, true, kind_name + ": facade verify") }
                Result.error(problem: e) => { expect(tally, false, kind_name + ": facade verify failed: " + e.message) }
            }
        }
        Result.error(problem: e) => {
            expect(tally, false, kind_name + ": facade creation failed: " + e.message)
        }
    }
}

// ---------------------------------------------------------------- interpreter runs

function run_xir(mutable tally: Tally, text: string, gc_name: string, label: string) -> any {
    let pr = stage1_interp_xir_parse.parse(text)
    when pr is {
        Result.ok(value: prog) => {
            return stage1_interp.interp_run_capture(prog, gc_name, [])
        }
        Result.error(problem: e) => {
            print("PARSE_FAIL " + label + ": " + e)
            expect(tally, false, label + ": parse")
            return none
        }
    }
    return none
}

function run_and_expect(mutable tally: Tally, text: string, label: string, expected_stdout: string, expected_code: integer) {
    let gcs: [string] = ["lxr", "zgc", "greentea", "datas"]
    let mutable first_stdout = ""
    let mutable gi = 0
    while gi < gcs.length() {
        let gc = gcs[gi]
        let r = run_xir(tally, text, gc, label + "/" + gc)
        if r != none then {
            let out = r as InterpRunOutcome
            expect(tally, out.ro_ok, label + "/" + gc + ": ok")
            expect_equal_text(tally, out.ro_gc_name, gc, label + "/" + gc + ": active gc name")
            expect(tally, out.ro_exit_code == expected_code, label + "/" + gc + ": exit code " + string(out.ro_exit_code) + " == " + string(expected_code))
            if gi == 0 then {
                first_stdout = out.ro_stdout
                expect_equal_text(tally, out.ro_stdout, expected_stdout, label + ": stdout matches expected")
            } else {
                expect_equal_text(tally, out.ro_stdout, first_stdout, label + "/" + gc + ": stdout identical to lxr run")
            }
        }
        gi += 1
    }
}

function run_and_expect_error(mutable tally: Tally, text: string, label: string, expected_stdout: string, expected_error_fragment: string) {
    let gcs: [string] = ["lxr", "zgc", "greentea", "datas"]
    let mutable gi = 0
    while gi < gcs.length() {
        let gc = gcs[gi]
        let r = run_xir(tally, text, gc, label + "/" + gc)
        if r != none then {
            let out = r as InterpRunOutcome
            expect(tally, not out.ro_ok, label + "/" + gc + ": not ok (trap)")
            expect_equal_text(tally, out.ro_stdout, expected_stdout, label + "/" + gc + ": pre-trap stdout")
            expect(tally, out.ro_error.contains(expected_error_fragment), label + "/" + gc + ": error contains `" + expected_error_fragment + "` (got " + out.ro_error + ")")
        }
        gi += 1
    }
}

function check_interp_programs(mutable tally: Tally) {
    // interp_scalar: exact stdout from the C23 reference run
    let scalar_out = "squares=333833500\nevens=50\nsign=-1,0,1\nbits=32\nshifts=1024,128\npartial\nscalar-ok:9\n"
    run_and_expect(tally, XIR_INTERP_SCALAR, "interp_scalar", scalar_out, 0)
    // arithmetic_core: recursive fib, gcd, sum_to, fizzbuzz, collatz, slices
    let arith_out = "fib30=832040\ngcd=21\nsum=5000050000\nfb=40,161,82,323\ncollatz_peak=261\nslice=x-a|3456\nlen=32\nchar=65:C\nbool=true/false\n"
    run_and_expect(tally, XIR_ARITHMETIC_CORE, "arithmetic_core", arith_out, 0)
    // cli_hello: map iteration/insertion and list summing
    let cli_out = "hello, selfhost!\nsum=31\na=3\n"
    run_and_expect(tally, XIR_CLI_HELLO, "cli_hello", cli_out, 0)
    // stage1_seed_module: record method, choice matching/iteration, closure
    // capture, builder, map, list sorting in place
    let seed_out = "point=9\nareas=27\nclosure=15\nbuilder=a0b1c2d3e4:10\nmap=3,2,1\nsorted=123589\n"
    run_and_expect(tally, XIR_SEED_MODULE, "stage1_seed_module", seed_out, 0)
    // exit_code: exit_program(7) stops execution preserving stdout and code
    let exit_out = "exit-fixture:before-exit\nexit-fixture:no-newline"
    run_and_expect(tally, XIR_EXIT_CODE, "exit_code", exit_out, 7)
    // interp_trap: divide by zero is a trap, stdout before trap preserved
    run_and_expect_error(tally, XIR_INTERP_TRAP, "interp_trap", "trap-fixture:before\n", "division by zero")
    // exception: throw, catch by record type, finally, boxes, closures, map
    let exc_out = "caught 42\nfinally\n11\n3true\n42\n"
    run_and_expect(tally, XIR_EXCEPTION, "exception", exc_out, 0)
    // array / string: lists, string indexing and slicing, builder, map, tuples, ranges
    let arr_out = "sum=38\nlen=8 pop=7 after=8\nchars=5 idx=b utf8=\u00e9\nslice=bc\u00e9|\u00e9\u4e2d\nconcat=abcd in=truetrue\nbuilder=x=42! tail|10\nkeys=2 has=truefalse val=2\ntuple=10,mid,3.5\nuntil=6\nthrough=10 in_until=truefalsetrue\nslice_list=3\njoin=a-b-c\n"
    run_and_expect(tally, XIR_ARRAY_STRING, "array_string", arr_out, 0)
}

function check_interp_gc_binding(mutable tally: Tally) {
    let gcs: [string] = ["lxr", "zgc", "greentea", "datas"]
    let mutable gi = 0
    while gi < gcs.length() {
        let gc = gcs[gi]
        let r = run_xir(tally, XIR_GC_PRESSURE, gc, "gc_binding/" + gc)
        if r != none then {
            let out = r as InterpRunOutcome
            expect(tally, out.ro_ok, "gc_binding/" + gc + ": program ok")
            expect_equal_text(tally, out.ro_stdout, "pressure-ok\n", "gc_binding/" + gc + ": stdout")
            expect(tally, out.ro_gc_allocations > 0, "gc_binding/" + gc + ": allocations counted (" + string(out.ro_gc_allocations) + ")")
            expect(tally, out.ro_gc_cycles > 0, "gc_binding/" + gc + ": automatic collections ran (" + string(out.ro_gc_cycles) + ")")
            print("INTERP_GC " + gc + " allocs=" + string(out.ro_gc_allocations) + " cycles=" + string(out.ro_gc_cycles) + " reclaimed=" + string(out.ro_gc_reclaimed_objects) + " live=" + string(out.ro_gc_live_objects) + " live_bytes=" + string(out.ro_gc_live_bytes) + " stdout=[" + out.ro_stdout + "]")
            expect(tally, out.ro_gc_reclaimed_objects > 0, "gc_binding/" + gc + ": garbage reclaimed (" + string(out.ro_gc_reclaimed_objects) + ")")
        }
        gi += 1
    }
}

function check_parser_robustness(mutable tally: Tally) {
    // Empty input is rejected with a clear message.
    when stage1_interp_xir_parse.parse("") is {
        Result.ok(value: _) => { expect(tally, false, "parser: empty text rejected") }
        Result.error(problem: e) => { expect(tally, e.contains("empty XIR text"), "parser: empty text message") }
    }
    // Malformed instruction reports the offending line number.
    let bad = "function main(slots=1, params=[]):\n  bogus stuff\n"
    when stage1_interp_xir_parse.parse(bad) is {
        Result.ok(value: _) => { expect(tally, false, "parser: malformed line rejected") }
        Result.error(problem: e) => { expect(tally, e.contains("line 2"), "parser: line number in error (" + e + ")") }
    }
    // UTF-8 BOM, CRLF line endings, blank lines and // or # comment lines.
    let bom_text = "\uFEFF// leading comment\r\n\r\n# hash comment\r\nfunction main(slots=4, params=[]):\r\n  t0 = int 42\r\n  t1 = string(t0)\r\n  t2 = builtin print(t1)\r\n  return\r\n"
    when stage1_interp_xir_parse.parse(bom_text) is {
        Result.ok(value: prog) => {
            let out = stage1_interp.interp_run_capture(prog, "lxr", [])
            expect(tally, out.ro_ok, "parser: BOM/CRLF/comments program ok")
            expect_equal_text(tally, out.ro_stdout, "42\n", "parser: BOM/CRLF/comments stdout")
        }
        Result.error(problem: e) => { expect(tally, false, "parser: BOM/CRLF/comments parse failed: " + e) }
    }
    // Flexible whitespace in function header, params list, call args.
    let flex = "function add(slots = 4, params = [ t0 , t1 ]):\n  t2 = t0 + t1\n  t3 = t2\n  return t3\nfunction main( slots = 6, params = [] ):\n  t0 = int 20\n  t1 = int 22\n  t2 = call add(t0,t1)\n  t3 = string(t2)\n  t4 = builtin print(t3)\n  return\n"
    when stage1_interp_xir_parse.parse(flex) is {
        Result.ok(value: prog) => {
            let out = stage1_interp.interp_run_capture(prog, "lxr", [])
            expect(tally, out.ro_ok, "parser: flexible whitespace program ok")
            expect_equal_text(tally, out.ro_stdout, "42\n", "parser: flexible whitespace stdout")
        }
        Result.error(problem: e) => { expect(tally, false, "parser: flexible whitespace parse failed: " + e) }
    }
    // Float bit constants with fewer than 16 hex digits must right-align.
    let float_text = "function main(slots=2, params=[]):\n  t0 = float 0x10000000000000\n  return\n"
    when stage1_interp_xir_parse.parse(float_text) is {
        Result.ok(value: prog) => {
            expect(tally, prog.functions.length() == 1 and prog.functions[0].xbody.length() >= 1, "parser: float program shape")
            if prog.functions.length() == 1 and prog.functions[0].xbody.length() >= 1 then {
                when prog.functions[0].xbody[0] is {
                    Stage1XirInstr.i_const_float_bits(payload: p) => {
                        expect(tally, p.bits == 4503599627370496, "parser: 14-digit hex float bits right-aligned (" + string(p.bits) + ")")
                    }
                    _ => { expect(tally, false, "parser: float instruction shape") }
                }
            }
        }
        Result.error(problem: e) => { expect(tally, false, "parser: float hex parse failed: " + e) }
    }
    // String literal escapes: \n \t \" \\ \xHH.
    let str_text = `function main(slots=2, params=[]):
  t0 = string "a\n\t\"\\\x41"
  return
`
    when stage1_interp_xir_parse.parse(str_text) is {
        Result.ok(value: prog) => {
            if prog.functions.length() == 1 and prog.functions[0].xbody.length() >= 1 then {
                when prog.functions[0].xbody[0] is {
                    Stage1XirInstr.i_const_string(payload: p) => {
                        expect_equal_text(tally, p.text, "a\n\t\"\\A", "parser: string escapes")
                    }
                    _ => { expect(tally, false, "parser: string instruction shape") }
                }
            } else {
                expect(tally, false, "parser: string program shape")
            }
        }
        Result.error(problem: e) => { expect(tally, false, "parser: string escapes parse failed: " + e) }
    }
    // Inline asm operands and clobbers are preserved.
    let asm_text = `function main(slots=4, params=[]):
  t0 = asm "nop" outs[=r t1] ins[r t2] clobbers[rax, rcx]
  return
`
    when stage1_interp_xir_parse.parse(asm_text) is {
        Result.ok(value: prog) => {
            if prog.functions.length() == 1 and prog.functions[0].xbody.length() >= 1 then {
                when prog.functions[0].xbody[0] is {
                    Stage1XirInstr.i_inline_asm(payload: p) => {
                        expect(tally, p.template == "nop", "parser: asm template")
                        expect(tally, p.outputs.length() == 1 and p.outputs[0].operand == "=r" and p.outputs[0].slot == 1, "parser: asm outputs")
                        expect(tally, p.inputs.length() == 1 and p.inputs[0].operand == "r" and p.inputs[0].slot == 2, "parser: asm inputs")
                        expect(tally, p.clobbers.length() == 2 and p.clobbers[0] == "rax" and p.clobbers[1] == "rcx", "parser: asm clobbers")
                    }
                    _ => { expect(tally, false, "parser: asm instruction shape") }
                }
            } else {
                expect(tally, false, "parser: asm program shape")
            }
        }
        Result.error(problem: e) => { expect(tally, false, "parser: asm parse failed: " + e) }
    }
    // Record/choice/variant headers tolerate extra spaces.
    let meta_text = "record Box   #0\nchoice Shape #1\n  variant   circle #0\nfunction main(slots=1, params=[]):\n  return\n"
    when stage1_interp_xir_parse.parse(meta_text) is {
        Result.ok(value: prog) => {
            expect(tally, prog.records.length() == 1 and prog.records[0].rm_name == "Box", "parser: record header spacing")
            expect(tally, prog.choices.length() == 1 and prog.choices[0].cm_variants.length() == 1 and prog.choices[0].cm_variants[0].vm_name == "circle", "parser: choice/variant header spacing")
        }
        Result.error(problem: e) => { expect(tally, false, "parser: meta spacing parse failed: " + e) }
    }
}

// ---------------------------------------------------------------- main

function main() {
    let mutable tally = Tally(t_total: 0, t_failed: 0)
    check_default_gc(tally)
    stress_graph(tally, "lxr", 200)
    stress_graph(tally, "zgc", 200)
    stress_graph(tally, "greentea", 200)
    stress_graph(tally, "datas", 200)
    check_interp_programs(tally)
    check_interp_gc_binding(tally)
    check_parser_robustness(tally)
    if tally.t_failed == 0 then {
        print("SELFTEST_OK " + string(tally.t_total) + " checks")
    } else {
        print("SELFTEST_FAIL " + string(tally.t_failed) + "/" + string(tally.t_total))
        exit_program(1)
    }
}
