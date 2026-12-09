//! 循环退出标志化简（flag 条件 → break）
//!
//! MIR 降低后的“找到即停”循环通常带一个标量局部量做退出标志：
//!
//! ```text
//! found = 0;                                  found = 0;
//! while (true) {                              while (true) {
//!   if (!(k < KEYS && found == 0)) break;  →    if (!(k < KEYS)) break;
//!   ...                                         if (hit) {
//!   if (hit) {                                    ...
//!     ...                                         break;   // 原 found = 1
//!     found = 1;                                } else { k = k + 1; }
//!   } else { k = k + 1; }                     }
//!   continue;
//! }
//! ```
//!
//! 另一种常见写法是标志本身就是循环条件（哨兵循环，如 JSON 解析器的
//! `while go == 1 { …; go = 0 }`）：
//!
//! ```text
//! go = 1;                                     while (true) {
//! while (true) {                            →   ...
//!   if (!(go == 1)) break;                      if (…) { … break }   // 原 go = 0
//!   if (…) { … go = 0 } else { … go = 0 }       else { … break }
//! }
//! ```
//!
//! 原写法每轮循环顶部都要多做一次标志比较，命中时还要把标志写回后回到
//! 顶部再比较一次；改成 `break` 后命中那一轮直接退出，条件比较完全消
//! 失。C 源里 `while (k < KEYS && !found)` 也有同样的开销——X 程序的 C
//! 参考版本用 `break` 表达，因此这个变换是补齐“源码写法不同带来的形状
//! 差异”，只依赖 IR 形状，不做基准特判。
//!
//! 安全条件：
//!
//! * 标志是函数的标量局部量（非 static/extern、非全局、未取地址），函数
//!   内没有 `goto`/`label`。
//! * 整个函数里标志只被**读取一次**——就是该循环的退出条件。
//! * 循环前紧邻一次 `flag = 继续值`；循环内对标志的写入全是字面量
//!   `flag = 退出值`（退出值 ≠ 继续值），且函数内没有其它写入。初始化
//!   字面量与条件里的继续值必须一致，第一次条件检查因此必然不退出。
//! * 循环内每次退出值写入都在**尾部位置**：其后（含沿途所有祖先块）
//!   只有 `continue`/`break`/`empty`，途中只经过 `if`/`compound`。把赋值
//!   换成 `break` 不会跳过任何后续语句。
//! * 组合条件另一侧的 `A` 是纯且不陷阱的标量测试：不含调用、内存访问、
//!   除法/取模、赋值/自增自减；也不读标志本身（读取计数会保证）。原写法
//!   在标志置位后的下一轮顶部会再求值一次 `A`，`A` 无副作用，跳过它不
//!   改变可观察行为。
//! * 循环体首句必须是该退出 `if`（降低后 `while` 的标准形状）。

use crate::sink::{collect_fn_facts, is_sinkable_scalar, FnFacts};
use crate::{
    BinaryOp, Block, Declaration, Expression, Function, Literal, Program, Statement, UnaryOp,
};

/// 对每个函数执行一次循环退出标志化简。
pub fn simplify_loop_flags(program: &mut Program) {
    for decl in &mut program.declarations {
        if let Declaration::Function(func) = decl {
            let count = simplify_in_function(func);
            if count > 0 {
                log::debug!(
                    "x-lir: 函数 {} 的 {} 处循环退出标志化简为 break",
                    func.name,
                    count
                );
            }
        }
    }
}

fn simplify_in_function(func: &mut Function) -> usize {
    let facts = collect_fn_facts(func);
    if facts.has_goto {
        return 0;
    }
    simplify_block(&mut func.body, &facts)
}

// ============================================================================
// 遍历
// ============================================================================

fn simplify_block(block: &mut Block, facts: &FnFacts) -> usize {
    let mut count = 0;
    let mut i = 0;
    while i < block.statements.len() {
        if i > 0 {
            if let Some(new_i) = try_simplify_loop(&mut block.statements, i, facts) {
                count += 1;
                // 化简后的循环体里还可能嵌套同类写法。
                count += simplify_stmt(&mut block.statements[new_i], facts);
                i = new_i + 1;
                continue;
            }
        }
        count += simplify_stmt(&mut block.statements[i], facts);
        i += 1;
    }
    count
}

fn simplify_stmt(stmt: &mut Statement, facts: &FnFacts) -> usize {
    match stmt {
        Statement::If(i) => {
            let mut count = simplify_stmt(&mut i.then_branch, facts);
            if let Some(e) = &mut i.else_branch {
                count += simplify_stmt(e, facts);
            }
            count
        }
        Statement::While(w) => simplify_stmt(&mut w.body, facts),
        Statement::DoWhile(d) => simplify_stmt(&mut d.body, facts),
        Statement::For(f) => {
            let mut count = 0;
            if let Some(init) = &mut f.initializer {
                count += simplify_stmt(init, facts);
            }
            count + simplify_stmt(&mut f.body, facts)
        }
        Statement::Switch(s) => {
            let mut count = 0;
            for case in &mut s.cases {
                count += simplify_stmt(&mut case.body, facts);
            }
            if let Some(d) = &mut s.default {
                count += simplify_stmt(d, facts);
            }
            count
        }
        Statement::Match(m) => {
            let mut count = 0;
            for case in &mut m.cases {
                count += simplify_block(&mut case.body, facts);
            }
            count
        }
        Statement::Try(t) => {
            let mut count = simplify_block(&mut t.body, facts);
            for catch in &mut t.catch_clauses {
                count += simplify_block(&mut catch.body, facts);
            }
            if let Some(finally) = &mut t.finally_block {
                count += simplify_block(finally, facts);
            }
            count
        }
        Statement::Compound(b) => simplify_block(b, facts),
        _ => 0,
    }
}

// ============================================================================
// 模式匹配与变换
// ============================================================================

/// `stmts[i - 1]` 是 `flag = 继续值` 且 `stmts[i]` 是带标志退出条件的
/// `while (true)` 时，把标志判断化简成 `break`。返回变换后 while 的新
/// 下标（前驱初始化语句被删除）。
fn try_simplify_loop(stmts: &mut Vec<Statement>, i: usize, facts: &FnFacts) -> Option<usize> {
    // 循环前紧邻的 `flag = 继续值;`
    let (flag, init_value) = {
        let Statement::Expression(Expression::Assign(lhs, rhs)) = &stmts[i - 1] else {
            return None;
        };
        let Expression::Variable(name) = strip_parens(lhs) else {
            return None;
        };
        let value = literal_int(rhs)?;
        (name.clone(), value)
    };

    // 循环形状与退出条件。
    let mut work = stmts[i].clone();
    let (continue_value, test) = {
        let Statement::While(w) = &work else {
            return None;
        };
        if !is_true_literal(&w.condition) {
            return None;
        }
        let Statement::Compound(body) = &*w.body else {
            return None;
        };
        let Some(Statement::If(break_if)) = body.statements.first() else {
            return None;
        };
        if break_if
            .else_branch
            .as_deref()
            .is_some_and(|e| !matches!(e, Statement::Empty))
        {
            return None;
        }
        if !is_break_stmt(&break_if.then_branch) {
            return None;
        }
        let Expression::Unary(UnaryOp::Not, inner) = strip_parens(&break_if.condition) else {
            return None;
        };
        // 退出条件有两种形态：`A && flag == 继续值`（组合）与哨兵循环的
        // `flag == 继续值`（标志本身就是循环条件）。
        let (cond_flag, cond_value, test) = match strip_parens(inner) {
            Expression::Binary(BinaryOp::LogicalAnd, left, right) => {
                if let Some((f, v)) = flag_literal_operand(left) {
                    (f, v, Some(&**right))
                } else if let Some((f, v)) = flag_literal_operand(right) {
                    (f, v, Some(&**left))
                } else {
                    return None;
                }
            }
            other => {
                let (f, v) = flag_literal_operand(other)?;
                (f, v, None)
            }
        };
        if cond_flag != flag {
            return None;
        }
        if let Some(t) = test {
            if !pure_exit_test(t) {
                return None;
            }
        }
        (cond_value, test.map(|t| (*strip_parens(t)).clone()))
    };
    // 初始化值必须等于条件里的继续值：第一次检查必然不退出，删掉哨兵
    // 条件后循环仍从第一轮开始执行。
    if continue_value != init_value {
        return None;
    }

    // 标志的访问事实：只读一次（即退出条件），写只来自初始化与尾部置位。
    let ty = facts.local_types.get(&flag)?;
    if !is_sinkable_scalar(ty) || facts.address_taken.contains(&flag) {
        return None;
    }
    if facts.reads.get(&flag).copied().unwrap_or(0) != 1 {
        return None;
    }

    // 干跑：数出合法的尾部“标志 = 退出值”写入。
    let Statement::While(w) = &mut work else {
        unreachable!()
    };
    let Statement::Compound(body) = &mut *w.body else {
        unreachable!()
    };
    let replaced = rewrite_tail_writes_block(body, &flag, continue_value, true, false);
    if replaced == 0 {
        return None;
    }
    // 初始化一次 + 循环内全部尾写 = 函数内全部写入。任何其它写入（即使
    // 不在循环体内）都会让总数对不上。
    let total_writes = facts.writes.get(&flag).copied().unwrap_or(0);
    if total_writes != replaced + 1 {
        return None;
    }

    // 应用：尾写换成 break；组合条件换成 !A，哨兵条件整句删除。
    let Statement::While(w) = &mut work else {
        unreachable!()
    };
    let Statement::Compound(body) = &mut *w.body else {
        unreachable!()
    };
    let applied = rewrite_tail_writes_block(body, &flag, continue_value, true, true);
    if applied != replaced {
        return None;
    }
    match test {
        Some(test) => {
            let Statement::If(break_if) = &mut body.statements[0] else {
                unreachable!()
            };
            break_if.condition = Expression::Unary(UnaryOp::Not, Box::new(test));
        }
        None => {
            // 哨兵循环：初始化值等于继续值，首轮检查必然落空。
            body.statements.remove(0);
        }
    }

    stmts[i] = work;
    stmts.remove(i - 1);
    Some(i - 1)
}

/// 尾部“标志 = 退出值” → `Break`。`tail` 表示当前语句之后（含祖先块
/// 之后）只剩 continue/break/empty；`apply` 为假时只计数不修改。
fn rewrite_tail_writes_block(
    block: &mut Block,
    flag: &str,
    continue_value: i64,
    tail: bool,
    apply: bool,
) -> usize {
    let n = block.statements.len();
    let mut after = vec![false; n];
    let mut acc = tail;
    for j in (0..n).rev() {
        after[j] = acc;
        acc = acc && tail_compatible(&block.statements[j]);
    }
    let mut count = 0;
    for j in 0..n {
        match &mut block.statements[j] {
            Statement::Expression(Expression::Assign(lhs, rhs)) => {
                let is_flag_write =
                    matches!(strip_parens(lhs), Expression::Variable(name) if name == flag);
                let is_exit_value = literal_int(rhs).is_some_and(|v| v != continue_value);
                if is_flag_write && after[j] && is_exit_value {
                    if apply {
                        block.statements[j] = Statement::Break;
                    }
                    count += 1;
                }
            }
            Statement::If(s) => {
                count += rewrite_tail_writes_stmt(
                    &mut s.then_branch,
                    flag,
                    continue_value,
                    after[j],
                    apply,
                );
                if let Some(e) = &mut s.else_branch {
                    count += rewrite_tail_writes_stmt(e, flag, continue_value, after[j], apply);
                }
            }
            Statement::Compound(b) => {
                count += rewrite_tail_writes_block(b, flag, continue_value, after[j], apply);
            }
            _ => {}
        }
    }
    count
}

fn rewrite_tail_writes_stmt(
    stmt: &mut Statement,
    flag: &str,
    continue_value: i64,
    tail: bool,
    apply: bool,
) -> usize {
    match stmt {
        Statement::Compound(b) => {
            rewrite_tail_writes_block(b, flag, continue_value, tail, apply)
        }
        Statement::Expression(Expression::Assign(lhs, rhs)) => {
            let is_flag_write =
                matches!(strip_parens(lhs), Expression::Variable(name) if name == flag);
            let is_exit_value = literal_int(rhs).is_some_and(|v| v != continue_value);
            if is_flag_write && tail && is_exit_value {
                if apply {
                    *stmt = Statement::Break;
                }
                1
            } else {
                0
            }
        }
        Statement::If(s) => {
            let mut count =
                rewrite_tail_writes_stmt(&mut s.then_branch, flag, continue_value, tail, apply);
            if let Some(e) = &mut s.else_branch {
                count += rewrite_tail_writes_stmt(e, flag, continue_value, tail, apply);
            }
            count
        }
        _ => 0,
    }
}

/// 其后还有语句时会执行，因此不能把前面的标志置位直接换成 break。
fn tail_compatible(stmt: &Statement) -> bool {
    matches!(
        stmt,
        Statement::Continue | Statement::Break | Statement::Empty
    )
}

// ============================================================================
// 小判定函数
// ============================================================================

/// `flag == 字面量` / `字面量 == flag`。
fn flag_literal_operand(e: &Expression) -> Option<(&str, i64)> {
    let Expression::Binary(BinaryOp::Equal, left, right) = strip_parens(e) else {
        return None;
    };
    if let Expression::Variable(name) = strip_parens(left) {
        if let Some(v) = literal_int(right) {
            return Some((name, v));
        }
    }
    if let Expression::Variable(name) = strip_parens(right) {
        if let Some(v) = literal_int(left) {
            return Some((name, v));
        }
    }
    None
}

/// 退出条件另一侧：纯、不陷阱、不读内存的标量测试。除法/取模可能触发
/// 整数除零陷阱，保守排除；调用一律不认（原写法在标志置位后可能少求值
/// 一次，只有无副作用时才等价）。
fn pure_exit_test(e: &Expression) -> bool {
    match strip_parens(e) {
        Expression::Literal(_) | Expression::Variable(_) => true,
        Expression::Unary(op, a) => {
            !matches!(
                op,
                UnaryOp::PreIncrement
                    | UnaryOp::PreDecrement
                    | UnaryOp::PostIncrement
                    | UnaryOp::PostDecrement
            ) && pure_exit_test(a)
        }
        Expression::Binary(op, a, b) => {
            !matches!(op, BinaryOp::Divide | BinaryOp::Modulo)
                && pure_exit_test(a)
                && pure_exit_test(b)
        }
        Expression::Ternary(a, b, c) => {
            pure_exit_test(a) && pure_exit_test(b) && pure_exit_test(c)
        }
        Expression::Cast(_, a) | Expression::SizeOfExpr(a) => pure_exit_test(a),
        Expression::SizeOf(_) | Expression::AlignOf(_) => true,
        Expression::Comma(items) => items.iter().all(pure_exit_test),
        // 调用、下标/字段/解引用、赋值、聚合构造都不认。
        _ => false,
    }
}

/// 整型/布尔字面量的值。
fn literal_int(e: &Expression) -> Option<i64> {
    match strip_parens(e) {
        Expression::Literal(
            Literal::Integer(v) | Literal::Long(v) | Literal::LongLong(v),
        ) => Some(*v),
        Expression::Literal(
            Literal::UnsignedInteger(v) | Literal::UnsignedLong(v) | Literal::UnsignedLongLong(v),
        ) => i64::try_from(*v).ok(),
        Expression::Literal(Literal::Bool(b)) => Some(*b as i64),
        _ => None,
    }
}

fn is_true_literal(e: &Expression) -> bool {
    matches!(
        strip_parens(e),
        Expression::Literal(Literal::Bool(true) | Literal::Integer(1))
    )
}

fn is_break_stmt(stmt: &Statement) -> bool {
    match stmt {
        Statement::Break => true,
        Statement::Compound(b) => {
            let mut seen = false;
            for s in &b.statements {
                match s {
                    Statement::Break if !seen => seen = true,
                    Statement::Empty => {}
                    _ => return false,
                }
            }
            seen
        }
        _ => false,
    }
}

fn strip_parens(mut e: &Expression) -> &Expression {
    while let Expression::Parenthesized(inner) = e {
        e = inner;
    }
    e
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{BinaryOp, Function, IfStatement, Type, Variable, WhileStatement};

    fn var(n: &str) -> Expression {
        Expression::Variable(n.to_string())
    }

    fn int(n: i64) -> Expression {
        Expression::Literal(Literal::Integer(n))
    }

    fn lt(a: Expression, b: Expression) -> Expression {
        Expression::Binary(BinaryOp::LessThan, Box::new(a), Box::new(b))
    }

    fn assign(name: &str, rhs: Expression) -> Statement {
        Statement::Expression(Expression::Assign(Box::new(var(name)), Box::new(rhs)))
    }

    fn decl(name: &str, ty: Type) -> Statement {
        Statement::Variable(Variable {
            name: name.to_string(),
            type_: ty,
            initializer: None,
            is_static: false,
            is_extern: false,
        })
    }

    fn compound(stmts: Vec<Statement>) -> Box<Statement> {
        Box::new(Statement::Compound(Block { statements: stmts }))
    }

    /// 构造样例：
    /// ```text
    /// long k; long found; long r; long hit;
    /// found = 0;
    /// while (true) {
    ///   if (!(k < 48 && found == 0)) break;
    ///   if (hit) { r = 1; found = 1 } else { k = k + 1 }
    ///   continue;
    /// }
    /// ```
    fn flag_loop(flag_tail: Vec<Statement>) -> Function {
        let mut then = vec![assign("r", int(1))];
        then.extend(flag_tail);
        let body = vec![
            Statement::If(IfStatement {
                condition: Expression::Unary(
                    UnaryOp::Not,
                    Box::new(Expression::Binary(
                        BinaryOp::LogicalAnd,
                        Box::new(lt(var("k"), int(48))),
                        Box::new(Expression::Binary(
                            BinaryOp::Equal,
                            Box::new(var("found")),
                            Box::new(int(0)),
                        )),
                    )),
                ),
                then_branch: Box::new(Statement::Break),
                else_branch: None,
            }),
            Statement::If(IfStatement {
                condition: var("hit"),
                then_branch: compound(then),
                else_branch: Some(compound(vec![assign(
                    "k",
                    Expression::Binary(BinaryOp::Add, Box::new(var("k")), Box::new(int(1))),
                )])),
            }),
            Statement::Continue,
        ];
        let mut f = Function::new("t", Type::Void);
        f.body = Block {
            statements: vec![
                decl("k", Type::Long),
                decl("found", Type::Long),
                decl("r", Type::Long),
                decl("hit", Type::Long),
                assign("found", int(0)),
                Statement::While(WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: compound(body),
                }),
                Statement::Return(Some(var("r"))),
            ],
        };
        f
    }

    fn run_flag_pass(mut f: Function) -> Function {
        let mut program = Program {
            declarations: vec![Declaration::Function(f.clone())],
        };
        simplify_loop_flags(&mut program);
        let Declaration::Function(updated) = &program.declarations[0] else {
            panic!("expected function");
        };
        f = updated.clone();
        f
    }

    #[test]
    fn rewrites_tail_flag_to_break() {
        let f = run_flag_pass(flag_loop(vec![assign("found", int(1))]));
        let text = format!("{}", f.body);
        // 初始化与条件里的标志判断都消失。
        assert!(!text.contains("found = 0"), "{text}");
        assert!(!text.contains("found == 0"), "{text}");
        assert!(!text.contains("found = 1"), "{text}");
        // 条件保留真正的退出比较，命中分支直接 break。
        assert!(text.contains("(k < 48)"), "{text}");
        assert!(!text.contains("&&"), "{text}");
        assert!(text.contains("break;"), "{text}");
    }

    #[test]
    fn does_not_rewrite_when_flag_read_after_loop() {
        let mut f = flag_loop(vec![assign("found", int(1))]);
        f.body.statements.push(assign("r", var("found")));
        let f = run_flag_pass(f);
        let text = format!("{}", f.body);
        assert!(text.contains("found == 0"), "{text}");
        assert!(text.contains("found = 1"), "{text}");
    }

    #[test]
    fn does_not_rewrite_when_flag_write_not_tail() {
        // 置位后还有语句要执行，换成 break 会跳过它。
        let f = run_flag_pass(flag_loop(vec![
            assign("found", int(1)),
            assign("r", int(2)),
        ]));
        let text = format!("{}", f.body);
        assert!(text.contains("found == 0"), "{text}");
        assert!(text.contains("found = 1"), "{text}");
    }

    #[test]
    fn does_not_rewrite_when_condition_reads_memory() {
        let mut f = flag_loop(vec![assign("found", int(1))]);
        let test = Expression::Call(
            Box::new(var("x_list_len")),
            vec![Expression::Variable("xs".to_string())],
        );
        let Statement::While(w) = &mut f.body.statements[5] else {
            panic!("while");
        };
        let Statement::Compound(body) = &mut *w.body else {
            panic!("body");
        };
        let Statement::If(break_if) = &mut body.statements[0] else {
            panic!("if");
        };
        break_if.condition = Expression::Unary(
            UnaryOp::Not,
            Box::new(Expression::Binary(
                BinaryOp::LogicalAnd,
                Box::new(test),
                Box::new(Expression::Binary(
                    BinaryOp::Equal,
                    Box::new(var("found")),
                    Box::new(int(0)),
                )),
            )),
        );
        let f = run_flag_pass(f);
        let text = format!("{}", f.body);
        assert!(text.contains("found == 0"), "{text}");
    }

    #[test]
    fn does_not_rewrite_when_flag_written_elsewhere() {
        let mut f = flag_loop(vec![assign("found", int(1))]);
        f.body.statements.push(assign("found", int(0)));
        let f = run_flag_pass(f);
        let text = format!("{}", f.body);
        assert!(text.contains("found = 1"), "{text}");
    }

    /// 哨兵循环：`go = 1; while (true) { if (!(go == 1)) break; …
    /// go = 0 … }`——标志本身就是循环条件，循环内两处尾部赋 0。
    fn sentinel_loop() -> Function {
        let mut f = Function::new("t", Type::Void);
        f.body = Block {
            statements: vec![
                decl("k", Type::Long),
                decl("go", Type::Long),
                decl("r", Type::Long),
                decl("hit", Type::Long),
                assign("go", int(1)),
                Statement::While(WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: compound(vec![
                        Statement::If(IfStatement {
                            condition: Expression::Unary(
                                UnaryOp::Not,
                                Box::new(Expression::Binary(
                                    BinaryOp::Equal,
                                    Box::new(var("go")),
                                    Box::new(int(1)),
                                )),
                            ),
                            then_branch: Box::new(Statement::Break),
                            else_branch: None,
                        }),
                        Statement::If(IfStatement {
                            condition: var("hit"),
                            then_branch: compound(vec![
                                assign("r", int(1)),
                                assign("go", int(0)),
                            ]),
                            else_branch: Some(compound(vec![
                                assign(
                                    "k",
                                    Expression::Binary(
                                        BinaryOp::Add,
                                        Box::new(var("k")),
                                        Box::new(int(1)),
                                    ),
                                ),
                                assign("go", int(0)),
                            ])),
                        }),
                        Statement::Continue,
                    ]),
                }),
                Statement::Return(Some(var("r"))),
            ],
        };
        f
    }

    #[test]
    fn rewrites_sentinel_flag_loop_to_break() {
        let f = run_flag_pass(sentinel_loop());
        let text = format!("{}", f.body);
        assert!(!text.contains("go = 1"), "{text}");
        assert!(!text.contains("go = 0"), "{text}");
        assert!(!text.contains("go == 1"), "{text}");
        // 两处尾部置位都变成 break，哨兵条件整句消失。
        assert_eq!(text.matches("break;").count(), 2, "{text}");
        assert!(!text.contains("if (!("), "{text}");
    }

    #[test]
    fn does_not_rewrite_sentinel_when_init_differs_from_continue_value() {
        let mut f = sentinel_loop();
        // go 初值 0 而条件是 go == 1：首轮检查就会退出，不能删条件。
        f.body.statements[4] = assign("go", int(0));
        let f = run_flag_pass(f);
        let text = format!("{}", f.body);
        assert!(text.contains("go == 1"), "{text}");
    }
}
