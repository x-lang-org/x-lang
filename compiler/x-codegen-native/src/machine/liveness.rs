//! 局部变量活跃区间分析。
//!
//! 后端把热标量提升到固定寄存器（“家”）时，原先按使用计数取前 N 名，每个
//! 函数最多占满寄存器池。可执行程序中大量变量的活跃范围互不重叠（例如
//! 相邻的两个循环各用自己的临时量），把这些变量分配到同一个寄存器不会
//! 改变语义，却能让寄存器池在每个循环里都“满员”。本模块把结构化控制流
//! 展开为语句图，用标准后向数据流求每个候选量的活跃区间；寄存器分配再对
//! 区间做贪心着色（见 `plan_promotion`）。
//!
//! 保守性约定：区间只允许比真实活跃范围**大**，绝不能小。任何无法安全
//! 建模的语句（`goto`、`try`）会让整个函数回退到不共享的旧策略。

use std::collections::{HashMap, HashSet};

use x_lir as lir;

/// 语句粒度上的活跃区间（闭区间，语句编号从 1 开始）。
/// `start = 0` 表示参数值在函数入口就写入寄存器。
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct LiveRange {
    pub start: u32,
    pub end: u32,
}

impl LiveRange {
    /// 两个区间是否在同一个程序点上同时活跃。
    pub fn overlaps(&self, other: &LiveRange) -> bool {
        self.start <= other.end && other.start <= self.end
    }
}

/// 计算 `candidates` 中每个局部量的活跃区间。
///
/// 返回 `None` 表示函数体含本模块不建模的控制流（`goto`/`try`），调用方
/// 应回退到保守策略。
pub fn intervals(
    body: &lir::Block,
    parameters: &[lir::Parameter],
    candidates: &HashSet<String>,
) -> Option<HashMap<String, LiveRange>> {
    let mut ids: HashMap<&str, u32> = HashMap::new();
    let mut names: Vec<&str> = Vec::new();
    for name in candidates {
        // 索引顺序无关紧要；用名字排序保证输出稳定。
        names.push(name.as_str());
    }
    names.sort_unstable();
    names.dedup();
    for (i, name) in names.iter().enumerate() {
        ids.insert(name, i as u32);
    }

    let mut builder = Builder {
        ids: &ids,
        nodes: Vec::new(),
        unsupported: false,
    };
    let entry = builder.lower_block(body, Vec::new());
    if builder.unsupported {
        return None;
    }
    let nodes = builder.nodes;

    // 后向数据流不动点：live_out = ∪ live_in(succ)，live_in = reads ∪ (live_out - writes)。
    let n = nodes.len();
    let mut live_in: Vec<HashSet<u32>> = vec![HashSet::new(); n];
    let mut live_out: Vec<HashSet<u32>> = vec![HashSet::new(); n];
    // 语句图规模很小，按逆序扫描通常数轮即收敛；上限只防御异常图。
    for _ in 0..(n * 2 + 16) {
        let mut changed = false;
        for i in (0..n).rev() {
            let mut out: HashSet<u32> = HashSet::new();
            for &s in &nodes[i].succ {
                out.extend(live_in[s as usize].iter().copied());
            }
            let mut inn = nodes[i].reads.clone();
            for &v in &out {
                if !nodes[i].writes.contains(&v) {
                    inn.insert(v);
                }
            }
            if out != live_out[i] {
                live_out[i] = out;
                changed = true;
            }
            if inn != live_in[i] {
                live_in[i] = inn;
                changed = true;
            }
        }
        if !changed {
            break;
        }
    }

    // 区间端点：语句点 i 的编号取 i+1。
    //   start：变量在该点之前已被定义且仍然需要（live_in），或在此写入；
    //   end  ：变量在该点之后仍然需要（live_out），或在此写入。
    if std::env::var_os("X_LIVE_DUMP").is_some() {
        let name_of = |id: &u32| names[*id as usize];
        for (i, node) in nodes.iter().enumerate() {
            let list = |s: &HashSet<u32>| {
                let mut v: Vec<&str> = s.iter().map(name_of).collect();
                v.sort_unstable();
                v.join(",")
            };
            log::debug!(
                "live node {} ({}): reads=[{}] writes=[{}] succ={:?} in=[{}] out=[{}]",
                i,
                node.label,
                list(&node.reads),
                list(&node.writes),
                node.succ,
                list(&live_in[i]),
                list(&live_out[i])
            );
        }
    }
    let mut ranges: HashMap<u32, LiveRange> = HashMap::new();
    for (i, node) in nodes.iter().enumerate() {
        let point = i as u32 + 1;
        for &v in live_in[i].iter().chain(node.writes.iter()) {
            ranges
                .entry(v)
                .and_modify(|r| r.start = r.start.min(point))
                .or_insert(LiveRange {
                    start: point,
                    end: point,
                });
        }
        for &v in live_out[i].iter().chain(node.writes.iter()) {
            ranges
                .entry(v)
                .and_modify(|r| r.end = r.end.max(point))
                .or_insert(LiveRange {
                    start: point,
                    end: point,
                });
        }
    }

    // 参数在入口序言里就被写进寄存器家：活跃范围必须从入口（0）开始，
    // 否则入口到第一次使用之间的另一个同名寄存器使用者会把值冲掉。
    for p in parameters {
        if let Some(&id) = ids.get(p.name.as_str()) {
            if let Some(r) = ranges.get_mut(&id) {
                r.start = 0;
            }
        }
    }

    let mut result = HashMap::new();
    for (name, &id) in &ids {
        if let Some(r) = ranges.get(&id) {
            result.insert((*name).to_string(), *r);
        }
    }
    let _ = entry;
    Some(result)
}

struct Node {
    /// 调试用的语句形态标签（仅出现在 `X_LIVE_DUMP` 输出里）。
    label: &'static str,
    reads: HashSet<u32>,
    writes: HashSet<u32>,
    succ: Vec<u32>,
}

struct Builder<'a> {
    ids: &'a HashMap<&'a str, u32>,
    nodes: Vec<Node>,
    unsupported: bool,
}

/// `break`/`continue` 的目标结点。
#[derive(Default, Clone)]
struct LoopCtx {
    /// break 目标的结点编号（循环之后的语句入口）。
    break_to: Vec<u32>,
    /// continue 目标（循环条件/自增结点）。
    continue_to: Vec<u32>,
}

impl<'a> Builder<'a> {
    fn add(
        &mut self,
        label: &'static str,
        reads: HashSet<u32>,
        writes: HashSet<u32>,
        succ: Vec<u32>,
    ) -> u32 {
        let id = self.nodes.len() as u32;
        self.nodes.push(Node {
            label,
            reads,
            writes,
            succ,
        });
        id
    }

    fn empty_node(&mut self, label: &'static str, succ: Vec<u32>) -> u32 {
        self.add(label, HashSet::new(), HashSet::new(), succ)
    }

    /// 自后向前展开语句块，返回块内所有“入口”结点（即没有块内前驱的
    /// 结点）。`succs` 是块正常结束时的后继。
    fn lower_block(&mut self, block: &lir::Block, succs: Vec<u32>) -> Vec<u32> {
        let mut succ = succs;
        for stmt in block.statements.iter().rev() {
            succ = self.lower_stmt(stmt, succ, &LoopCtx::default());
        }
        succ
    }

    fn lower_block_ctx(
        &mut self,
        block: &lir::Block,
        succs: Vec<u32>,
        ctx: &LoopCtx,
    ) -> Vec<u32> {
        let mut succ = succs;
        for stmt in block.statements.iter().rev() {
            succ = self.lower_stmt(stmt, succ, ctx);
        }
        succ
    }

    fn lower_stmt(
        &mut self,
        stmt: &lir::Statement,
        succs: Vec<u32>,
        ctx: &LoopCtx,
    ) -> Vec<u32> {
        use lir::Statement;
        match stmt {
            Statement::Empty | Statement::Label(_) | Statement::Declaration(_) => succs,
            Statement::Expression(e) => {
                let (reads, writes) = expr_rw(e, self.ids);
                vec![self.add("expr", reads, writes, succs)]
            }
            Statement::Variable(var) => {
                // 无初值的声明在机器码层不写任何东西（只是分配帧槽）；
                // 把它当作写会让人为地延长活跃区间，使所有局部量互相冲突。
                if var.initializer.is_none() {
                    return succs;
                }
                let mut reads = HashSet::new();
                if let Some(init) = &var.initializer {
                    let (r, _) = expr_rw(init, self.ids);
                    reads = r;
                }
                let writes = id_of(self.ids, &var.name)
                    .into_iter()
                    .collect::<HashSet<_>>();
                vec![self.add("decl", reads, writes, succs)]
            }
            Statement::Compound(b) => self.lower_block_ctx(b, succs, ctx),
            Statement::If(i) => {
                let then_entry = self.lower_stmt(&i.then_branch, succs.clone(), ctx);
                let mut cond_succ = then_entry;
                match &i.else_branch {
                    Some(e) => cond_succ.extend(self.lower_stmt(e, succs, ctx)),
                    None => cond_succ.extend(succs),
                }
                let (reads, writes) = expr_rw(&i.condition, self.ids);
                vec![self.add("if", reads, writes, cond_succ)]
            }
            Statement::While(w) => {
                // 条件结点：真→循环体，假→循环之后；循环体末尾回边到条件。
                let header = self.empty_node("loop", Vec::new());
                let inner_ctx = LoopCtx {
                    break_to: succs.clone(),
                    continue_to: vec![header],
                };
                let mut body_entry = self.lower_stmt(&w.body, vec![header], &inner_ctx);
                let (reads, writes) = expr_rw(&w.condition, self.ids);
                body_entry.extend(succs);
                self.nodes[header as usize] = Node {
                    label: "while",
                    reads,
                    writes,
                    succ: body_entry,
                };
                vec![header]
            }
            Statement::DoWhile(d) => {
                let cond = self.empty_node("loop", Vec::new());
                let inner_ctx = LoopCtx {
                    break_to: succs.clone(),
                    continue_to: vec![cond],
                };
                let body_entry = self.lower_stmt(&d.body, vec![cond], &inner_ctx);
                let (reads, writes) = expr_rw(&d.condition, self.ids);
                let mut cond_succ = body_entry.clone();
                cond_succ.extend(succs);
                self.nodes[cond as usize] = Node {
                    label: "dowhile",
                    reads,
                    writes,
                    succ: cond_succ,
                };
                body_entry
            }
            Statement::For(f) => {
                // 条件结点总是建立（无条件时表示恒真，只有 break 能离开）。
                let cond = self.empty_node("loop", Vec::new());
                // continue 目标：有自增则先自增、再回条件。
                let continue_to = match &f.increment {
                    Some(inc) => {
                        let (reads, writes) = expr_rw(inc, self.ids);
                        self.add("for_inc", reads, writes, vec![cond])
                    }
                    None => cond,
                };
                let inner_ctx = LoopCtx {
                    break_to: succs.clone(),
                    continue_to: vec![continue_to],
                };
                let mut body_entry = self.lower_stmt(&f.body, vec![continue_to], &inner_ctx);
                let (cond_reads, cond_writes) = match &f.condition {
                    Some(c) => expr_rw(c, self.ids),
                    None => (HashSet::new(), HashSet::new()),
                };
                body_entry.extend(succs.clone());
                self.nodes[cond as usize] = Node {
                    label: "for",
                    reads: cond_reads,
                    writes: cond_writes,
                    succ: body_entry,
                };
                match &f.initializer {
                    Some(init) => self.lower_stmt(init, vec![cond], &LoopCtx::default()),
                    None => vec![cond],
                }
            }
            Statement::Switch(sw) => {
                let mut header_reads = HashSet::new();
                let (r, _) = expr_rw(&sw.expression, self.ids);
                header_reads.extend(r);
                let mut succ = succs.clone();
                for case in &sw.cases {
                    let (r, _) = expr_rw(&case.value, self.ids);
                    header_reads.extend(r);
                    let entry = self.lower_stmt(&case.body, succs.clone(), ctx);
                    succ.extend(entry);
                }
                if let Some(d) = &sw.default {
                    succ.extend(self.lower_stmt(d, succs.clone(), ctx));
                }
                vec![self.add("switch", header_reads, HashSet::new(), succ)]
            }
            Statement::Match(m) => {
                let (reads, writes) = expr_rw(&m.scrutinee, self.ids);
                let mut succ = succs.clone();
                for case in &m.cases {
                    let body_entry = self.lower_block_ctx(&case.body, succs.clone(), ctx);
                    let mut entry = body_entry.clone();
                    if let Some(g) = &case.guard {
                        let (r, w) = expr_rw(g, self.ids);
                        let mut guard_succ = body_entry;
                        guard_succ.extend(succs.clone());
                        entry = vec![self.add("match_guard", r, w, guard_succ)];
                    }
                    succ.extend(entry);
                }
                vec![self.add("match", reads, writes, succ)]
            }
            Statement::Try(_) | Statement::Goto(_) => {
                self.unsupported = true;
                succs
            }
            Statement::Break => vec![self.add("break", HashSet::new(), HashSet::new(), ctx.break_to.clone())],
            Statement::Continue => vec![self.add(
                "continue",
                HashSet::new(),
                HashSet::new(),
                ctx.continue_to.clone(),
            )],
            Statement::Return(e) => {
                let (reads, writes) = match e {
                    Some(e) => expr_rw(e, self.ids),
                    None => (HashSet::new(), HashSet::new()),
                };
                vec![self.add("return", reads, writes, Vec::new())]
            }
        }
    }
}

fn id_of(ids: &HashMap<&str, u32>, name: &str) -> Option<u32> {
    ids.get(name).copied()
}

/// 表达式的读集合与写集合（写只可能是变量目标的直接写）。
///
/// 保守性：三元/逗号等两侧都会读的形态按并集处理；`sizeof(expr)` 即便
/// 不求值也计入读取（只会扩大区间）。
fn expr_rw(e: &lir::Expression, ids: &HashMap<&str, u32>) -> (HashSet<u32>, HashSet<u32>) {
    let mut reads = HashSet::new();
    let mut writes = HashSet::new();
    walk_expr(e, ids, &mut reads, &mut writes);
    (reads, writes)
}

fn walk_expr(
    e: &lir::Expression,
    ids: &HashMap<&str, u32>,
    reads: &mut HashSet<u32>,
    writes: &mut HashSet<u32>,
) {
    use lir::{Expression, UnaryOp};
    match e {
        Expression::Literal(_) | Expression::SizeOf(_) | Expression::AlignOf(_) => {}
        Expression::Variable(name) => {
            if let Some(id) = id_of(ids, name) {
                reads.insert(id);
            }
        }
        Expression::Unary(op, inner) => {
            walk_expr(inner, ids, reads, writes);
            if matches!(
                op,
                UnaryOp::PreIncrement
                    | UnaryOp::PreDecrement
                    | UnaryOp::PostIncrement
                    | UnaryOp::PostDecrement
            ) {
                if let Expression::Variable(name) = strip_parens(inner) {
                    if let Some(id) = id_of(ids, name) {
                        writes.insert(id);
                    }
                }
            }
        }
        Expression::Binary(_, l, r) => {
            walk_expr(l, ids, reads, writes);
            walk_expr(r, ids, reads, writes);
        }
        Expression::Ternary(c, a, b) => {
            walk_expr(c, ids, reads, writes);
            walk_expr(a, ids, reads, writes);
            walk_expr(b, ids, reads, writes);
        }
        Expression::Assign(target, value) => {
            walk_expr(value, ids, reads, writes);
            // 直接赋值不读取目标的旧值。
            walk_lvalue(target, ids, reads, writes, false);
        }
        Expression::AssignOp(_, target, value) => {
            walk_expr(value, ids, reads, writes);
            // 读改写：目标本身也是读取。
            walk_lvalue(target, ids, reads, writes, true);
        }
        Expression::Call(callee, args) => {
            walk_expr(callee, ids, reads, writes);
            for a in args {
                walk_expr(a, ids, reads, writes);
            }
        }
        Expression::Index(base, index) => {
            walk_expr(base, ids, reads, writes);
            walk_expr(index, ids, reads, writes);
        }
        Expression::Member(obj, _) | Expression::PointerMember(obj, _) => {
            walk_expr(obj, ids, reads, writes);
        }
        Expression::AddressOf(inner) => {
            // 取地址本身读取基对象；被取地址的变量已禁止提升。
            walk_expr(inner, ids, reads, writes);
        }
        Expression::Dereference(inner) => walk_expr(inner, ids, reads, writes),
        Expression::Cast(_, inner) | Expression::Parenthesized(inner) => {
            walk_expr(inner, ids, reads, writes);
        }
        Expression::SizeOfExpr(inner) => walk_expr(inner, ids, reads, writes),
        Expression::Comma(items) => {
            for item in items {
                walk_expr(item, ids, reads, writes);
            }
        }
        Expression::InitializerList(items) => {
            for item in items {
                walk_initializer(item, ids, reads, writes);
            }
        }
        Expression::CompoundLiteral(_, items) => {
            for item in items {
                walk_initializer(item, ids, reads, writes);
            }
        }
    }
}

/// 赋值目标：变量是直接写；解引用/成员/下标按“读地址、不写局部变量”处理。
/// `read_target` 表示目标值在写之前是否被读取（`+=`、`++`）。
fn walk_lvalue(
    target: &lir::Expression,
    ids: &HashMap<&str, u32>,
    reads: &mut HashSet<u32>,
    writes: &mut HashSet<u32>,
    read_target: bool,
) {
    use lir::Expression;
    match strip_parens(target) {
        Expression::Variable(name) => {
            if let Some(id) = id_of(ids, name) {
                if read_target {
                    reads.insert(id);
                }
                writes.insert(id);
            }
        }
        other => walk_expr(other, ids, reads, writes),
    }
}

fn walk_initializer(
    init: &lir::Initializer,
    ids: &HashMap<&str, u32>,
    reads: &mut HashSet<u32>,
    writes: &mut HashSet<u32>,
) {
    use lir::Initializer;
    match init {
        Initializer::Expression(e) => walk_expr(e, ids, reads, writes),
        Initializer::List(items) => {
            for item in items {
                walk_initializer(item, ids, reads, writes);
            }
        }
        Initializer::Named(_, inner) => walk_initializer(inner, ids, reads, writes),
        Initializer::Indexed(index, inner) => {
            walk_expr(index, ids, reads, writes);
            walk_initializer(inner, ids, reads, writes);
        }
    }
}

fn strip_parens(e: &lir::Expression) -> &lir::Expression {
    match e {
        lir::Expression::Parenthesized(inner) => strip_parens(inner),
        other => other,
    }
}

/// 在 `registers` 个寄存器家之间分配候选量，返回 名字 -> 寄存器下标。
///
/// 分两步：
/// 1. **选取**：按区间起点扫描，维护“当前覆盖点”的活跃集合；超过容量时
///    淘汰权重最低的区间（同权重淘汰结束最晚者）。区间图的最大团等于
///    最大重叠数，因此这样选出的集合一定能用 `registers` 个寄存器着色，
///    且不会像逐变量贪心那样在“11 个变量抢 10 个寄存器”时多淘汰 6 个。
/// 2. **着色**：按起点顺序给每个选中的区间分配最早空出的寄存器。
pub fn allocate(
    candidates: &[(u64, String)],
    ranges: &HashMap<String, LiveRange>,
    registers: usize,
) -> HashMap<String, usize> {
    let mut out = HashMap::new();
    if registers == 0 {
        return out;
    }
    // 只保留有活跃区间的候选，按 (start, name) 排序保证确定性。
    let mut items: Vec<(u64, String, LiveRange)> = candidates
        .iter()
        .filter_map(|(score, name)| {
            ranges
                .get(name)
                .map(|r| (*score, name.clone(), *r))
        })
        .collect();
    items.sort_by(|a, b| {
        a.2.start
            .cmp(&b.2.start)
            .then_with(|| a.1.cmp(&b.1))
    });

    let n = items.len();
    let mut selected = vec![false; n];
    // 活跃集合存区间下标；每个起点处最多 registers 个。
    let mut active: Vec<usize> = Vec::new();
    for i in 0..n {
        let start = items[i].2.start;
        active.retain(|&j| items[j].2.end >= start);
        active.push(i);
        selected[i] = true;
        if active.len() > registers {
            // 淘汰：权重最低；同权重时淘汰结束最晚的（腾出更多未来空间）。
            let mut victim = 0;
            for (pos, &j) in active.iter().enumerate() {
                let (wj, ej) = (items[j].0, items[j].2.end);
                let (wv, ev) = (items[active[victim]].0, items[active[victim]].2.end);
                if wj < wv || (wj == wv && ej > ev) {
                    victim = pos;
                }
            }
            selected[active[victim]] = false;
            active.remove(victim);
        }
    }

    // 着色：区间图按起点贪心，可用寄存器数 = 最大重叠数。
    let mut free_at = vec![0u32; registers];
    for (i, item) in items.iter().enumerate() {
        if !selected[i] {
            continue;
        }
        let range = item.2;
        if let Some(slot) = free_at.iter().position(|&end| end < range.start) {
            free_at[slot] = range.end;
            out.insert(item.1.clone(), slot);
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use lir::{BinaryOp, Block, Expression, Literal, Parameter, Statement, Variable};

    fn var(name: &str) -> Expression {
        Expression::Variable(name.to_string())
    }

    fn assign(name: &str, value: Expression) -> Statement {
        Statement::Expression(Expression::Assign(
            Box::new(var(name)),
            Box::new(value),
        ))
    }

    fn decl(name: &str, init: Option<Expression>) -> Statement {
        Statement::Variable(Variable {
            name: name.to_string(),
            type_: lir::Type::Double,
            initializer: init,
            is_static: false,
            is_extern: false,
        })
    }

    fn block(stmts: Vec<Statement>) -> Block {
        Block { statements: stmts }
    }

    fn candidates(names: &[&str]) -> HashSet<String> {
        names.iter().map(|s| s.to_string()).collect()
    }

    #[test]
    fn sequential_lifetimes_are_disjoint() {
        // a = 1; use a; b = 2; use b;  — a 与 b 的生命周期不重叠。
        let body = block(vec![
            decl("a", Some(Expression::Literal(Literal::Double(1.0)))),
            Statement::Expression(Expression::Binary(
                BinaryOp::Add,
                Box::new(var("a")),
                Box::new(Expression::Literal(Literal::Double(2.0))),
            )),
            decl("b", Some(Expression::Literal(Literal::Double(3.0)))),
            Statement::Expression(Expression::Binary(
                BinaryOp::Add,
                Box::new(var("b")),
                Box::new(Expression::Literal(Literal::Double(4.0))),
            )),
        ]);
        let ranges = intervals(&body, &[], &candidates(&["a", "b"])).unwrap();
        let a = ranges["a"];
        let b = ranges["b"];
        assert!(!a.overlaps(&b), "a={a:?} b={b:?}");
    }

    #[test]
    fn live_across_loop_covers_body() {
        // i 在循环条件中使用、循环体内不写：区间必须覆盖整个循环体。
        let body = block(vec![
            Statement::While(lir::WhileStatement {
                condition: Expression::Binary(
                    BinaryOp::LessThan,
                    Box::new(var("i")),
                    Box::new(Expression::Literal(Literal::Integer(10))),
                ),
                body: Box::new(Statement::Compound(block(vec![decl(
                    "t",
                    Some(Expression::Literal(Literal::Double(1.0))),
                )]))),
            }),
            Statement::Expression(Expression::Binary(
                BinaryOp::Add,
                Box::new(var("t")),
                Box::new(Expression::Literal(Literal::Double(1.0))),
            )),
        ]);
        let ranges = intervals(&body, &[], &candidates(&["i", "t"])).unwrap();
        let i = ranges["i"];
        // t 只在循环体（第 2 条语句）里定义、循环后读取，二者区间必然相交。
        assert!(i.overlaps(&ranges["t"]), "i={i:?} t={:?}", ranges["t"]);
    }

    #[test]
    fn parameter_starts_at_entry() {
        let body = block(vec![Statement::Expression(Expression::Binary(
            BinaryOp::Add,
            Box::new(var("p")),
            Box::new(Expression::Literal(Literal::Integer(1))),
        ))]);
        let params = vec![Parameter {
            name: "p".to_string(),
            type_: lir::Type::Long,
        }];
        let ranges = intervals(&body, &params, &candidates(&["p"])).unwrap();
        assert_eq!(ranges["p"].start, 0);
    }

    #[test]
    fn loop_condition_variable_range_covers_back_edge() {
        // while (i < 10) { x = x + i; i = i + 1 }：x 的区间必须跨越回边，
        // 即覆盖到循环体最后一条语句（i 的自增）。
        let body = block(vec![Statement::While(lir::WhileStatement {
            condition: Expression::Binary(
                BinaryOp::LessThan,
                Box::new(var("i")),
                Box::new(Expression::Literal(Literal::Integer(10))),
            ),
            body: Box::new(Statement::Compound(block(vec![
                assign(
                    "x",
                    Expression::Binary(BinaryOp::Add, Box::new(var("x")), Box::new(var("i"))),
                ),
                assign(
                    "i",
                    Expression::Binary(
                        BinaryOp::Add,
                        Box::new(var("i")),
                        Box::new(Expression::Literal(Literal::Integer(1))),
                    ),
                ),
            ]))),
        })]);
        let ranges = intervals(&body, &[], &candidates(&["i", "x"])).unwrap();
        // i 在回边处仍活跃，其区间右端应覆盖循环体最后一条语句（结点序 3）。
        assert!(ranges["i"].end >= 3, "i={:?}", ranges["i"]);
        assert_eq!(ranges["i"].start, 1);
    }

    #[test]
    fn goto_falls_back() {
        let body = block(vec![Statement::Goto("done".to_string())]);
        assert!(intervals(&body, &[], &candidates(&["a"])).is_none());
    }

    #[test]
    fn clique_spills_only_one() {
        // 11 个区间在同一段完全重叠，只有 10 个寄存器：应恰好淘汰权重
        // 最低的一个，而不是把所有低权重区间全部放弃。
        let mut cands = Vec::new();
        let mut ranges = HashMap::new();
        for i in 0..11u64 {
            let name = format!("v{i}");
            cands.push((i + 1, name.clone()));
            ranges.insert(
                name,
                LiveRange {
                    start: 3,
                    end: 40,
                },
            );
        }
        let assigned = allocate(&cands, &ranges, 10);
        assert_eq!(assigned.len(), 10);
        assert!(!assigned.contains_key("v0"), "最低权重应被淘汰");
        for i in 1..11u64 {
            assert!(assigned.contains_key(&format!("v{i}")));
        }
    }

    #[test]
    fn disjoint_ranges_share_registers() {
        // 20 个互不重叠的区间只需要 2 个寄存器即可全部提升。
        let mut cands = Vec::new();
        let mut ranges = HashMap::new();
        for i in 0..20u64 {
            let name = format!("v{i}");
            cands.push((1, name.clone()));
            ranges.insert(
                name,
                LiveRange {
                    start: i as u32 * 2 + 1,
                    end: i as u32 * 2 + 1,
                },
            );
        }
        let assigned = allocate(&cands, &ranges, 2);
        assert_eq!(assigned.len(), 20);
        // 同一寄存器上的区间两两不重叠。
        for slot in 0..2 {
            let mut spans: Vec<LiveRange> = assigned
                .iter()
                .filter(|(_, &s)| s == slot)
                .map(|(n, _)| ranges[n])
                .collect();
            spans.sort_by_key(|r| r.start);
            for w in spans.windows(2) {
                assert!(!w[0].overlaps(&w[1]), "{:?}", w);
            }
        }
    }
}
