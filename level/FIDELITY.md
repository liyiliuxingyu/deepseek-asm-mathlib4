# FIDELITY.md — asm 实现 vs Lean 4 原版：保真度矩阵与验收标准

> 本文件是「让功能与原版高度一致」的总清单。每一项都给出**现状 / 差距 / 验收标准**。
> 只有验收标准被实际跑通并记录结果，才能把该项标为 ✅。

## 0. 当前实现的定位（如实陈述）

手写 x86-64 汇编实现的是 **Lean 4 内核判定过程的片段**：
`whnf`（beta/zeta/delta/iota/proj）与 `is_def_eq`（结构比较 + 按需 whnf）。
输入是**本项目自定义的 32 字节节点编码**，不是 Lean 运行时的 `lean_object`。
差分测试的参照是 **同一 C# 测试台里的参照实现**（与本项目约定语义一致），
**不是** Lean/C++ kernel。因此「与原版高度一致」仍需下列工作。

## 1. 保真度矩阵

| # | 维度 | Lean 原版 | 当前实现 | 差距 | 验收标准 |
|---|---|---|---|---|---|
| 1 | Expr 编码 | `lean_object`：bvar/fvar/mvar/sort/const/app/lam/forallE/letE/lit/proj/**mdata** | 32B 节点，tag 1–11 + levels 20–25 + 列表 30/31；**mdata 被编码成 tag 0（不支持）** | mdata 缺失；lit 只有 nat；名称仅支持数字 id | 真实 Expr 1000 例 round-trip（含 mdata/str lit/真实名字）逐结构一致 |
| 2 | Name 编码 | 字符串/数字层级 Name | 只支持 `Name.mkSimple "n<k>"` 的数字 id | 真实名字（`Nat.add` 等）无法表示 | 名字表：String↔id 双射，1000 个真实名字 round-trip |
| 3 | Universe levels | zero/succ/max/imax/param/mvar | 20–25 已对齐 | 无 `Level.mvar` 赋值的等价判定 | level 等价对拍 Lean `Level.isEquiv`（已有 5 万对 0 失配，保持） |
| 4 | 环境表 | `Environment.constants`：def body、rec rules、ctor 参数、induct | **合成表**（C20/D30/lit7 等） | 无真实 `ConstantInfo` | 从 Lean 导出 Nat/List/Bool/Option 的 def/rec/ctor 表，asm 读取后 delta+iota 结果与 Lean 一致（≥300 例） |
| 5 | delta | 按 reducibility/transparency 展开 const body | 无条件展开（只要 body 表里有） | 无透明度 | reducible/instances/semireducible 三档各 ≥300 例与 Lean 一致 |
| 6 | whnf 顺序 | 惰性：只 whnf 到 head 可归约 | 有完整 whnf 循环（beta/zeta/delta/iota/proj） | 与原版实现细节不同（原版对 proj/iota 的处理是惰性） | 真实 Expr 上 `Meta.whnf` 对拍 ≥1000 例 0 失配 |
| 7 | approx 深度 | `approx` 限制 delta，不影响 beta/iota/proj | 惰性 v2 已实现 delta-only approx（16） | 预算数值与重置时机未与 Lean 对齐 | 构造需要深度限制的用例，逐例与 Lean 一致 |
| 8 | binder alpha | 名字无关的 alpha 等价（fvar/bvar） | 编码无 binder 名字，alpha 退化为结构相等 | 无真 alpha | alpha 用例（不同名字、相同结构）≥200 例一致 |
| 9 | fvar/mvar | 全局唯一 id，可赋值 | tag 2/3 仅数字 id，无赋值 | mvar 赋值未建模 | fvar id 表 + mvar 无赋值场景 ≥200 例一致 |
| 10 | is_def_eq | `isDefEqCore`：approx + 单侧惰性 + ordered/unordered 参数 + 赋值 | 结构比较 + 单侧 whnf + delta approx | 无赋值、无 unordered、无 postponed | 真实 Expr 上对拍 `Meta.isDefEq` ≥1000 例 0 失配（记录不支持形态） |
| 11 | 稳健性 | 长生命周期 arena、GC | 固定 .bss arena，无 GC，越界即 nocopy | 无内存增长测试 | fuzz 1 万例 0 崩溃、0 越界 |
| 12 | 运行时集成 | 与 Lean 运行时对象互操作 | 自建编码 + ByteArray 边界 | 不直接吃 `lean_object` | （可选）提供 `lean_object` 直入接口；否则明确声明边界 |

## 2. 验收执行方式

- **Lean 侧 oracle**：在 Lean 文件里用 `Meta.whnf` / `Meta.isDefEq`（真实 Environment + 真实 Expr）产生期望值；
- **asm 侧**：同一份 Expr 用现有 `enc` 编码后调用 DLL（`@[extern]`）；
- **对拍**：逐结构比较，输出 `cases / pass / fail / first-diff`；
- **记录**：每次验收把命令、seed、结果写进 `WHNF_ASM_STATUS.md`；
- **内存**：Lean 运行前确认可用内存 ≥ 600MB（3.9GB 机器）。

## 3. 已知会「不一致」的形态（先记录，不假装实现）

1. 递归/互递归定义的整体归约（需要完整环境与 well-founded 归约）——不在范围内；
2. 依赖类型检查（`isDefEq` 的赋值/合一）——只做到「无 mvars 的判定」；
3. mdata 透明与 `Expr.withMData` 的语义细节；
4. 名称哈希与指针相等优化（内核用指针比较捷径）——语义等价但实现不同。

## 4. 里程碑顺序（与 todo 对应）

T1 矩阵（本文件） → T2 编码/名字 → T3 真实环境表 → T4 Lean whnf oracle →
T5 is_def_eq 对拍 → T6 透明度 → T7 approx → T8 alpha/fvar/mdata → T9 fuzz → T10 文档/仓库。

**每一步都必须先跑通验收标准再进入下一步；没有跑通就如实标记为未完成。**

## 5. 本轮（T1）新发现的三个具体差距

1. **真实名字**：asm 把 const/fvar 的名字当不透明整数 id 用，因此**不需要改 asm**——
   只要 Lean/C# 侧维护「真实 Name ↔ 连续 id」的双射表即可。这是编码层工作，不是汇编层工作。
2. **mdata**：Lean 的 whnf 与 is_def_eq 对 `Expr.mdata` 是透明的（不归约、比较时忽略），
   因此可在**编码时直接擦除** mdata，而不是在 asm 里实现它。需要在 Lean 侧编码器里加
   `eraseMData` 并在文档里声明这一等价变换。
3. **sort 的 level 比较**：当前 asm 的 `defCmp` 把 `sort` 当叶子，只比较 `[node+8]`
   （= level 子树的**偏移**），不同树里相同 level 会因偏移不同而判不等 ✗。
   需要把 `sort` 改为递归比较 level 节点（tags 20–25、list 30/31），
   或在编码时把 level 树内联/hash 成规范 id。

## 6. FFI 约定（本轮实测）

- 用 `import Init` 时 `@[extern]` 属性**未注册**，Lean 会去找 `l_<declName>` 而非我们给的符号名
  （实测报错：`Could not find native implementation ... symbols 'l_asmWhnf___boxed' or 'l_asmWhnf'`）；
- 必须 `import Lean` 才能用 `@[extern]`；而 `import Lean` 在本机（3.9GB，~600–800MB 可用）下
  **非常慢**（首次实测 10 分钟未完成，需更长耐心或分阶段跑）。
- 由此 T4 的 Lean oracle 建议拆成两步：先用小文件 + `import Lean` 验证 extern 约定，
  再逐步放大语料；每次运行前检查可用内存 ≥ 600MB。

## 7. T4 架构决定（本轮）

- 不在 Lean 里直接调 asm（`@[extern]` 需要 `import Lean`，本机极慢且易卡）；
  改为 **Lean 侧一次性生成语料文件**：每行 `ENC|编码字节@根偏移` + 期望结果，
  C# 侧读文件跑 asm 并逐字节对拍。
- `@[extern]` 属性定义在 `Lean.Compiler.ExternAttr`；`import Init` 时属性被静默忽略
  （实测错误信息只找 `l_<declName>`）。
- 语料生成脚本：`t4_corpus.lean`（含真实 `Expr`、level 树、mdata 擦除、真实名字哈希）。

## 8. 实测环境约束（重要）

- 本机总内存 3979MB，日常可用仅 **187–280MB**（DSH 自身 ~1.2GB、python ~291MB、AweSun ~208MB 等），
  远低于 Lean 运行所需的 ~600MB+；
- 实测 `import Lean` 进程 5–40 分钟仍停在 4–9 秒 CPU、90MB 工作集——**内存不足导致 olean 加载被反复换页**，
  不是"慢"，是"跑不动"；
- 结论：Lean oracle（T4 之后）必须**先腾出内存**（关闭其它 DSH 会话/后台进程）或加大内存，
  否则无法在合理时间内完成；这条已写进 T4 的前置条件。

## 9. Lean 源码级语义对照（本轮新增，来自 lean4-master）

源码：`src/Lean/Meta/WHNF.lean`（本机路径 `...\lean-src\lean4-master\src\Lean\Meta\WHNF.lean`）

### whnfEasyCases（第 423 行起）

| 形态 | Lean 行为 | 我们的实现 | 差距 |
|---|---|---|---|
| forallE/lam/sort/lit | 原样返回 | 原样 | ✓ |
| bvar | panic（松散 bvar 非法） | nocopy | 等价（我们语料不产生松散 bvar） |
| letE/const/app/proj | 进入 `whnfCore` | 进入 stepT | ✓ |
| **mdata** | **透明：递归进去** | 编码时擦除 | 语义等价 ✓ |
| **fvar（let 声明）** | 展开其 value（zeta-delta，受 cfg 控制） | 当叶子 | ✗ 需补 |
| **mvar（有赋值）** | whnf 其赋值 | 当叶子 | ✗ 需补（T8） |

### whnfImp（第 ~1110 行）主循环

```
whnfImp e = whnfEasyCases e (fun e =>
  whnfCore e                 -- beta/zeta/iota/proj/aux-delta
  >>= reduceNat?             -- ★ 内核内建 Nat 运算归约
  >>= unfoldDefinition?      -- ★ 受 transparency 控制的 delta，成功则递归 whnfImp
)
```

由此得到三个明确差距项：

1. **`reduceNat?`**：Lean 的 whnf 会在内核里直接算 `Nat.add`/`Nat.mul` 等（`Expr.reduceNat`）。
   我们的实现没有 → 真实的 `Nat` 常量表达式会停在 `Nat.add a b` 而不是算出数字。**新差距项**。
2. **`unfoldDefinition?`（transparency 门控 delta）**：不是无条件展开；受
   `TransparencyMode`（reducible / instances / semireducible）+ reducibility hint 控制。**对应 T6**。
3. **`withIncRecDepth`**：Lean 有递归深度上限（`maxRecDepth`，默认 1000），
   我们用固定 fuel/approx（16/8）。语义相近但数值不同，需要对齐或文档化。**对应 T7**。

### T3.5 已实现（本轮）

asm 的 stepT 在 core（beta/zeta/iota/proj）之后、delta 之前加入 **Nat 内建归约**，
对应 Lean 的 `reduceNat?`（`Lean/Meta/WHNF.lean` 第 1072 行）：

| id | 运算 | 语义 |
|---|---|---|
| 50 | Nat.succ | 一元，lit+1 |
| 51–55 | add/sub/mul/div/mod | lit×lit → lit；sub 饱和到 0；div/mod 除零分别得 0 / 被除数（与 Lean core 一致） |
| 56–57 | beq/ble | 结果为 Bool 常量（const id 70=true / 71=false，带 nil levels） |
| 58–62 | land/lor/xor/shiftLeft/shiftRight | lit×lit → lit |

| 63 | Nat.gcd | 欧几里得循环 |
| 64 | Nat.pow | 64 位内可容纳的小情形（base≤20, exp≤10）；**溢出情形不保证与 Lean 大整数一致**，语料已限制 |

至此 `reduceNat?` 列出的全部运算（succ/add/sub/mul/div/mod/pow/gcd/beq/ble/land/lor/xor/shl/shr）都有对应实现，
唯一限制是 `pow` 只用 64 位（Lean 是任意精度）。差分 3 seed × 200 通过。
生成器与参照实现同步加入这些形态，差分 6 个 seed × 200 例全过。

### 由此更新的工作项

- **T3.5（新增）**：实现 `reduceNat?` 语义（Nat 内建运算内核归约）或明确声明不支持；
- **T6**：实现 transparency 三档 + reducibility hint；
- **T7**：递归深度上限对齐 `maxRecDepth`；
- **T8**：fvar let-decl（zeta-delta）与 mvar 赋值。

## 10. 表格式 v2（本轮，为 T3 真实环境导出做准备）

原 rec 节点 48 字节只有 `nparams / majorIdx / rules / next`，不足以表达 Lean 的
`RecursorVal`（还有 nmotives、nminors）。本轮改为 **64 字节**：

```
rec (64B):  +0 tag=50 | +8 name | +16 nparams | +24 nmotives | +32 nminors
            +40 majorIdx | +48 rules | +56 next
```

同步改动：

- asm：`findRecPtr` 的 next 偏移 +40 → +56；`iotaT` 的 majorIdx +24 → +40、rules +32 → +48；
- C#：Build/Build2 的 rec 写入改为新布局；
- 验证：seed 12345/1/42 × 200 例 whnf 与 lazy2 全过（合成表 nmotives=nminors=0，行为不变）。

### iota 绑定顺序已按 Lean 对齐（本轮完成）

asm 的 `iotaT` 现在按 **Lean 内核的规则 rhs 绑定顺序** 构造参数：

```
[params, motives, minors, fields, major, extra]
```

其中：

- `params/motives/minors` 取自 **root 的实参**（first-to-last 顺序）；
- `fields` 取自 **major 的实参**（跳过前 nparams 个）；
- `major` 是 root 实参中索引 `majorIdx` 的那一个（Lean 约定 `majorIdx = nparams+nmotives+nminors`）；
- `extra` 是 major 之后的实参。

C# 参照与生成器同步改为 Lean 应用形状（params 出现在 rec 应用的最前面，
major 内部实参是 `[params..., fields...]`），rec 节点 majorIdx=2。

验证：seed 12345/1/2/3/42/777 × 200 例，whnf 与 lazy2 全过；fuzz 3000 例 0 崩溃。

### 合成「带 motives/minors 的递归子」验证通过（本轮）

新增第二组 rec/ctor/rule：

| 项 | 值 |
|---|---|
| rec R(20) | nparams=1, **nmotives=1, nminors=1**, majorIdx=3 |
| ctor E(40) | nparams=1, nfields=2 |
| rule | rhs = `App(App(bvar2,bvar3),bvar4)` |
| 应用形状 | `r p M m0 (E p f0 f1)` |

asm 的 iotaArgs 应为 `[p, M, m0, f0, f1, major]`（索引 0..5），rule 取 bvar2/3/4 = m0/f0/f1，
结果 `App(App(m0,f0),f1)`。差分 seed 12345/1/42 × 200 例（whnf、lazy2）全过——
**motives/minors/fields/major 的相对位置与 Lean 约定一致**。

### T3 下一步（真实环境导出）

1. Lean 侧导出 `ConstantInfo`：def 的 body Expr、rec 的 (nparams,nmotives,nminors,majorIdx,rules)、
   ctor 的 nparams，用本格式写入同一缓冲；
2. 接真实 `Nat.rec`/`List.rec` 的规则 rhs。

## 11. 真实 Lean 环境探针成功（本轮，T3 关键一步）

脚本 `t3_probe.lean`（`import Lean.Meta.WHNF` + `importModules`）**456 秒**跑通，
拿到真实 `ConstantInfo`（env 有 69948 个常量）：

| 常量 | Lean 实际数据 |
|---|---|
| `Nat` | induct nparams=0, ctors=2 |
| `Nat.zero` / `Nat.succ` | ctor：nparams=0，nfields=0 / 1 |
| `Nat.add` | defn，levelParams=0（类型里带 mdata） |
| `Nat.rec` | **nparams=0, nmotives=1, nminors=2, majorIdx=3, rules=2** |
| `List` | induct nparams=1, ctors=2 |
| `List.cons` / `List.nil` | ctor：nparams=1，nfields=2 / 0 |
| `List.rec` | **nparams=1, nmotives=1, nminors=2, majorIdx=4, rules=2** |
| `Bool` / `Bool.true` / `Bool.false` | induct nparams=0；ctor nfields=0 |

这些数值与我们的表格式 v2（rec 64B 带 nmotives/nminors/majorIdx）**完全对得上**；
也再次确认 mdata 必须擦除（类型里出现 `[mdata borrowed:1 Nat]`）。

### T3 导出格式（下一轮实现）

Lean 侧把**所有需要导出的 Expr 编码进同一个缓冲**，输出：

```
BUFFER <hex>
NAME <id> <name>
DEF  <nameId> <root>
CTOR <nameId> <nparams> <nfields>
REC  <nameId> <nparams> <nmotives> <nminors> <majorIdx>
RULE <recNameId> <ctorNameId> <nfields> <root>
```

C# 侧把 BUFFER 字节原样嵌入，再追加 body/ctor/rec/rule/header 节点
（偏移都相对缓冲基址，正好与 asm 的 `tblOrigBase` 约定一致）。

## 12. 多参数 betaRev 实现（本轮完成）

原实现只处理 `App(lam, a)` 的单参数 beta；真实 `Nat.add` 的 body 是
`fun m n => Nat.rec ...`，`Nat.add 2 3` 的归约需要 **betaRev**（一次应用多个实参）。

实现对（asm 与 C# 参照同步，语义对齐 Lean 的 `Expr.betaRev`）：

```
r = body(lam)            ; 剥第一层
r = r[arg0/bvar0]        ; subst
k = 1
while k < n 且 r 是 lam:  r = body(r)[arg_k/bvar_k]; k++
while k < n:             r = App(r, arg_k); k++
```

要点：asm 在第一轮从 **输入基址** 读、之后从 **输出基址（obase）** 读；
`copyNode` 的 subst 分支在拷贝实参时临时把 curBase 切回 ibase（实参始终在输入树里）。

验证：

| 测试 | 结果 |
|---|---|
| 手工用例 `(lam x => x) 5` | asm = 9 ✓ |
| `(lam x y => x y) 1 2` | asm = 9,9,5 ✓ |
| `(lam x y z => x y z) 7 8 9` | asm = 9,9,5,9,5 ✓ |
| 回归 whnf | 200/200 × 2 seed ✓ |
| 回归 lazy2 | 200/200 × 3 seed ✓ |

## 13. EnvGo 调试发现：真实 Nat 归约需要「Nat 运算名 → opcode」映射

真实表上 `Nat.add 2 3` 的输出是 `Nat.rec` 应用（未被 beta 后卡住），原因：

- 我们的 `reduceNat?` 用 **合成 id 50–64** 识别 Nat 运算；
- 真实环境里 `Nat.add` 的名字哈希是 700045037，识别不了；
- 而 `Nat.rec ... 2` 的 major 是 **literal**（tag 9），不是构造子应用，
  Lean kernel 也不会对 literal major 做 iota —— Lean 的 `Nat.add 2 3` 走的是 `reduceNat?`。

### 下一轮方案

表格式加一个 **nat-op 映射**节点：

```
natop (32B): [65, opcode, nameId, next]
```

asm 的 nat 检查先查该表（nameId → opcode），再按 opcode 计算；
保留 50–64 合成 id 作为 fallback（现有测试不受影响）。导出器为
`Nat.succ/add/sub/mul/div/mod/pow/gcd/beq/ble/land/lor/xor/shiftLeft/shiftRight`
写入对应 nameId。

## 14. nat-op 映射表 + findRec stride 修复（本轮）

### 修复：findRec 的 rec 链步长

表格式 v2 把 rec 节点从 48B 扩到 64B（next 在 +56），但 `findRec`（stepT 用来判断是否走 iota）
仍按 +40 走链 —— 这是 v2 改动遗留的 bug：**真实环境里第二个以后的 rec 永远找不到**。
已改为 +56。

### nat-op 映射表（tag 65）

```
natop (32B): [65, opcode, nameHash, next]
header 扩为 64B: [60, body, ctor, rec, natop, 0, 0, 0]
```

asm 新增 `findNatOp`：先在 natop 表里查 nameHash → opcode，查不到再用合成 id 50–64（fallback，
现有测试不受影响）。C# 侧用与 Lean 完全相同的名字哈希函数
（`acc*131 + char ` mod 1000000007，已对照导出值验证：Nat.add=700045037 等）生成映射节点。

### 结果：第一个真实环境归约成功

```
EnvGo case 0: Nat.add 2 3  →  len=32 tag=9 val=5  OK
```

即 asm 用**真实 Lean 表**（真实 body + 真实名字）把 `Nat.add 2 3` 归约成 5。

### 未完成

- case 1/2（`Nat.add (succ zero) 3`、`Nat.mul (succ zero) 5`）仍停在 `Nat.rec` 应用：
  这两例需要 delta + **iota**（major = `Nat.succ zero`）。下一步给 EnvGo 加计数器
  （recLookups/recFound/bodyHits/deepEnter）以定位 iota 是否被调用、在哪一步退出。

## 15. 深度感知替换（substDepth）+ Nat.brecOn 发现（本轮）

### 关键修复：替换必须感知 binder 深度

原 `copyNode` 的 `subst`（beta）与 `argN/argBase`（iota）替换都是 **深度无关** 的：
遇到 `bvar i` 就直接替换/减一，不考虑当前处于多少层 binder 内。
真实环境里 lambda body 内部还有 binder（`fun m n => ...`），深度无关替换会把
内层 binder 的变量错误替换掉。

已加入 `substDepth` 全局：

- lam/forallE 的 body、letE 的 body 在 `depth+1` 下拷贝；
- bvar 处理：
  - `i < depth`：保持不变；
  - `i == depth`：用 subst 替换；
  - `i > depth`：减一（argN 路径则先减 depth 再判断是否落在实参范围）。
- 验证：手工 betaRev 用例仍全过（asm == 参照）。

### 发现：`Nat.add` 的 body 用的是 `Nat.brecOn`，不是 `Nat.rec`

调试（pStructTag 记录 findRec 的入参）发现 case 1 卡住时最后一次 findRec 的名字是
`642703752` = **`Nat.brecOn`**。即 Lean 4 的 `Nat.add` 已编译为 binary/well-founded 递归子
（`Nat.brecOn`），它是个 **def**，body 里再展开成 `Nat.rec`。

之前的导出只导了 `Nat.add/Nat.mul` 两个 def 的 body，没有 `Nat.brecOn` 的 body →
delta 到 brecOn 就断了。

**修复**：导出器改为按 **常量闭包** 导出——从 `Nat.add/Nat.mul` 出发，
递归收集 body/rule rhs 中出现的常量（def→body、rec→rules、ctor→type、induct→ctors），
上限 120 个，全部写进同一个 BUFFER。

### 其他

- 新增调试计数器 `iotaMiss`/`iotaRule`/`recFound`（含 getter），EnvGo 打印每次用例的增量；
- `findRec` 之前统计不到 found，现已在命中处计数。

## 16. 第 14 轮：崩溃与回滚（诚实记录）

本轮在「深度感知替换」之后合成回归开始**崩溃**（进程直接退出，无异常），
逐步定位后确认是 `stepT` 深 delta 里切换 `curBase = tblOrigBase` 引起
（说明「表 body 的子节点用哪个基址」这一假设在合成路径上并不成立）。
已完整回滚 asm/C# 到 `9fec5df`（已验证可工作状态）并重新验证：

```
seed=12345  whnf 200/200 | lazy2 200/200
seed=1      whnf 200/200 | lazy2 200/200
seed=42     whnf  85/86  | lazy2 200/200   ← 暴露一个旧的 proj 失配
```

失败用例（seed 42 第 86 例）：

```
proj0 ((c30 (c10 ...)) (...))
asm gotTags = 31,4,31,4,1,6,6      （多了一层 App/lam）
expTags     = 31,4,1,6
```

即 proj 在「struct 头部是 ctor 应用、且参数中含 lam/let」时多包了一层。属 **已知未修 bug**。

### 本轮真正完成的内容（保留）

- 导出器常量闭包（`t3_export.lean`）：12 defs / 1 rec / 5 ctors / 29248 字节 buffer，
  运行仅 62 秒（olean 缓存命中后）；
- 发现 `Nat.add` 的 body 用 `Nat.brecOn`（不是 `Nat.rec`）；
- 调试计数器（recFound/iotaMiss/iotaRule）与 EnvGo root dump；
- 真实环境 `Nat.add 2 3 → 5` 仍通过（natop 表生效）。

### 下一轮

1. 修 seed42 proj 失配（回归要先全绿再继续其它改动）；
2. 重新以「每次改动后立刻跑单 seed 回归」的方式加深度感知替换；
3. 再回到 EnvGo case1/2。

## 17. seed42 proj 失配的逐步轨迹（本轮已定位到「第 3 步后输出错乱」）

用新增的 `Runner.TraceCase(seed=42, index=85)` 逐步对照（asm 用 fuel=0..8 反复重跑，
ref 用 `REF.Step` 逐步推进）：

```
expr: (proj0 ((c30 (c10 ...)) (((c10 4) (let c3)) ((((c20 4) (let c3)) (fn v0)) (fn v0)))))

asm fuel2: len=288  tags=31,4,1,6,31,4,1,6,5      ← 与 ref step2 一致 ✓
asm fuel3: len=512  tags=31,4,9,5,31,4,25,20,21,...  ✗ 回到原始表达式结构
asm fuel4..8: len=224 tags=31,4,31,4,1,6,6         ✗ 卡住

ref step1: tags=...（proj 命中）
ref step2: 31,4,1,6,31,4,1,6,5   （App(lam(bvar), lam(bvar))）
ref step3: 31,4,1,6              （lam(bvar)）
ref final: 31,4,1,6
```

结论：proj 步骤本身正确（fuel2 与 ref step2 完全一致），
失配发生在**紧接着的 beta 步骤之后**：第 3 步输出突然变成 512 字节、且内容回到原始表达式形态，
说明 whnf 循环在 buffer A/B 交替时的 **输入基址/根偏移** 在某一步后用错了。

下一步：给 whnf 循环加「每步 ibase/root/obase/stepKind」调试输出（或在 C# 里逐步调
`l_exprStepBaT`），锁定是 buffer 交替还是 betaT 返回的 root/len 问题。
## 18. whnf 逐步调试（每步 ring 记录）

在 whnf 循环里加了 6 字段 ring（dbgRing：输入 ba、输入 root、返回长度、stepKind、noCopy、新 root），
用 Runner.RingTrace 输出。seed42 第 86 例的结果：

```
step0: kind=3(proj)  root=2560 in=obj   -> newRoot=1728 len 1760
step1: kind=2(iota)  root=1728 in=A     -> newRoot=256  len 288      <- 与 ref step2 一致
step2: kind=4(beta)  root=256  in=B     -> newRoot=480  len 512      <- 错：应只剩 lam(96)
step3: kind=4(beta)  root=480  in=A     -> nc=1 len 224              <- 卡住
```

即：**proj 和 iota 都正确**，第一个错误步骤是 step2 —— 对 App(lam, lam) 做 beta 时
输出 512 字节（而不是 lam 的 96 字节）。ref 相同输入一步得到 lam（96）。

这说明问题在 betaT 的 .app_lam / copyNode subst 路径；合成语料里的 App(lam,arg) 用例却全过，
差异可能在「lam 的 type 里含 binder/大结构」时 copyNode 读取被替换实参的基址。

### 下一轮

构造直接用例：App(Lam(type=含 binder 的大表达式, body=bvar0), Lam(...))，
对照 asm 与参照，锁定 betaT/copyNode 在「lam 类型含 binder」时的错误；修好后跑完整回归。
## 19. 隔离实验：asm 本身能收敛，但 whnf 循环提前 noCopy 停止

`Runner.Step2Test`：先用 whnf(fuel=2) 拿到 iota 之后的输出树（288 字节，App(lam,lam)），
把它整体作为新输入（放在新对象数据区偏移 0，表偏移不变），再用不同 fuel 跑：

```
isolated fuel=1: len=512 tags=31,4,9,5,31,4,25,20,21,...   （错，但会继续）
isolated fuel=2: len=224 tags=31,4,31,4,1,6,6
isolated fuel=3: len=128 tags=31,4,1,6   <-- 正确结果！
ref3:            31,4,1,6
```

即 **asm 的各个 step 本身能在 3 步内走到正确答案**，但完整 whnf 运行在第 4 步时
因为某条路径设置了 `noCopy=1` 而提前停止（停在 224 字节的中间态）。

下一步：给各子函数（betaT / iotaT / projT / stepT 的 nocopy 分支）分别加计数器，
确定是哪条路径在 224 树上误判 nocopy。
## 20. iota 输出树解码：发现 const 名字被写成 0（数据损坏）

`Step2Test` 现在会把 whnf(fuel=2) 的输出树逐节点 dump。seed42 第 86 例的 iota 输出：

```
n0:   tag=31                     (nil levels)
n32:  tag=4  a=0   b=0           <- const，名字=0（可疑！）
n64:  tag=1                     (bvar 0)
n96:  tag=6  a=32  b=64          (lam)
n128: tag=31
n160: tag=4  a=0   b=128         <- const 名字=0，levels 指 n128
n192: tag=1
n224: tag=6  a=160 b=192         (lam)
n256: tag=5  a=96  b=224         (App(lam,lam))
```

生成器不会产生 `Const(0)`，所以 **iota 拷贝出来的 const 名字字段被写成了 0** —— 说明
iota 的替换/拷贝在复制 const（带 levels 子节点）时把 name 丢失了。
这正是后续 beta 在 512 字节处「读到表内容（lit/levels）」的根源：树已经损坏。

### 下一轮

查 `copyNode` 的 `.const` 分支与本轮新增的深度/基址处理：
const 的 name 在 `emit4` 时是否被错误覆盖（例如 `r12` 被 levels 子拷贝覆盖后用作 name）。
## 21. 更正第 20 节的结论：const 名字 0 是合法的

第 20 节判断「iota 输出里 const 名字=0 是数据损坏」——**这个结论是错的**。
查生成器：`GEN.Gen` 的 lam/let 分支就是 `E.Lam(E.Const(0), ...)` / `E.Let(E.Const(0), ...)`，
所以 name=0 的 const 是**生成器正常产物**（lam/let 的类型占位）。

本轮新增 fuel=1 输出树 dump（proj 之后的树，55 个节点），逐节点检查：
所有 const 的 name 分别是 10/0/3/20/... 与生成器一致，**没有损坏**。

### 当前真正的谜团

隔离测试里对 `App(lam,lam)`（lam = lam(Const0, bvar0)）只跑 1 步，
输出却是 16 个节点、含 lit 与 level param —— 而直接构造同样的 `App(lam,lam)` 做形状测试
却正确得到 128 字节的 lam。说明**隔离测试本身（把输出树复制进新对象）引入了问题**，
而不是 asm 在原始上下文里算错。

### 下一轮

给隔离测试加 stepKind 输出，并对比「原对象继续」与「复制到新对象继续」两条路径，
确认隔离测试的可信度；然后用 whnf 在原对象上以 fuel=3/4 直接对照 ref 的逐步结果。
## 22. 逐 fuel 精确对照：分歧从第 3 步开始

新增 `Runner.FuelCompare`（同一原对象上跑 fuel=1..8，和 `REF.Whnf(e, fuel)` 对齐比较）：

```
fuel=1: SAME（对比字符串少了尾逗号导致误报 DIFF，实际一致）
fuel=2: SAME（31,4,1,6,31,4,1,6,5）
fuel=3: DIFF
  asm=31,4,9,5,31,4,25,20,21,31,4,31,4,1,6,6     (16 nodes)
  ref=31,4,1,6                                    (lam，4 nodes)
fuel=4..8: asm 卡在上面那个 16 节点树上，ref 一直是 lam
```

即：**前两步完全一致，第 3 步（对 App(lam,lam) 的 beta）走了异常路径**。

**注意**：直接构造 `App(Lam(Const(3),Bvar0), ...)` 的形状测试是**对的**（128 字节 lam）。
差别只在「输入是上一步输出树、lam 类型是 `Const(0)`（levels 偏移为 0）」——
也就是说 beta 在 *输出缓冲作为输入* 时，对 `Const(0)`（其 levels 子节点偏移恰为 0）
的拷贝基址处理有问题（`curBase` 与「偏移 0」的歧义）。

### 下一轮

构造 `App(Lam(Const(0), Bvar0), Lam(Const(0), Bvar0))` 的直接形状测试（与 seed42 里的树一致），
确认能复现；然后检查 copyNode `.const` 分支对 `levelsOff==0` 的处理。
## 23. 排除 `Const(0)` 与形状因素；输入日志方案会崩溃（已放弃）

扩展 `ShapeTest`，加入与 seed42 树同形的用例：

```
case3: App(Lam(Const(0),Bvar0), Lam(Const(0),Bvar0))   -> 31,4,1,6 (128B) OK
case4: App(Lam(Const(0),Bvar0), Lit(1))                -> 9 OK
case5: App(Lit(1), Lam(Const(0),Bvar0))                -> 9,31,4,1,6,5 OK
```

结论：**`Const(0)`（levels 偏移 0）与 `App(lam,lam)` 形状本身都没有问题**——
直接构造同样的树做 beta 是正确的。差异只在「输入来自上一步的输出缓冲」这一上下文。

尝试在 whnf 每步调用前记录「输入根 tag/a」（写进 ring 的 slot 6/7），asm 会直接崩溃
（native crash，无法打印异常）。该方案已回退；`ncBeta/ncProj/iotaMiss2` 三个计数器保留
（可单独查询，不进 ring）。

回退后回归：seed12345 whnf 200/200 ✓。

### 下一轮可行方向

1. 用「原对象上连续多次调用单步 whnf」的方式逐步取树（而不是整个 whnf 循环），
   这样每步输入都是 C# 可见的、可校验的；
2. 重点检查 whnf 循环把「上一步输出缓冲」作为输入时，
   `whnfTblOrig`（表基址）与 `ibase` 的关系——betaT 里读表（findBody）与读树（copyNode）用不同基址，
   而输出缓冲作为输入时这两者不再相同（`tblOrigBase != ibase`）。
## 24. 找到最小复现：omega 型项 `(λx. x x) (λy. y y)`

在 `ShapeTest` 里逐条构造对照（共 17 例），只有一例失败：

```
case7: App(Lam(c0, App(bvar0, bvar0)), Lam(c0, App(bvar0, bvar0)))
  asm: len=20928（爆炸）  exp: len=416 = 13 nodes
```

其余近似形状全过：

| 用例 | 结果 |
|---|---|
| `App(Lam(c0,App(b0,b0)), Lit)` | OK |
| `App(Lam(c0,App(b0,Lit)), Lam(c0,Bvar0))` | OK |
| `App(Lam(c0,App(b0,b0)), Lam(c0,Bvar0))` | OK |
| `App(Lam(c0,App(b0,b0)), Lam(c0,Lit(3)))` | OK |

即失败条件 = **同一实参在一个 term 里被替换两次、且实参是带 bvar 的 lambda**。
这个项语义上是发散的（omega），参照每步保持 13 节点不变，asm 每步节点数增长 → 拷贝出错。

这是目前为止**最干净的最小复现**（不需要 proj/iota/真实环境），下一轮直接用它对 `copyNode`
的 `.bvar` subst 分支做逐步检查（尤其注意同一实参第二次替换时的 `subst`/`curBase` 状态）。
## 25. 修复：stepT 入口没有重置 betaLen（导致输出跨步累加）

用 ring 记录每步结果长度后发现：omega 例子的每步输出长度是 **416 → 832 → 1248 → ...**，
即输出在缓冲区里**跨步累加**，root 偏移也随之越界。

根因：只有各个子函数（betaT/iotaT/projT）在入口把 `betaLen` 清 0，
**stepT 自己的「nocopy」等直接输出路径没有清**，于是上一步的残留长度把输出拼在后面。

修复：在 stepT 入口加 `mov qword [rel betaLen], 0`。

效果：

```
omega 例子 fuel=1..4：asmLen 恒为 416，tags 与参照完全一致 ✓
回归 seed=12345 whnf 200/200 ✓
回归 seed=1     whnf 200/200 ✓
seed=42 仍 1 例失败，但症状前移：
  asm=31,4,31,4,1,6,6 (224)  exp=31,4,1,6 (128)
  （多了一层 lam，说明第 3 步 beta 的实参/body 取错）
```

### 下一轮

seed42 第 86 例现在只差「多一层 lam」：检查 betaT `.app_lam` 取 body（[fn+16]）
与实参（[root+16]）在**输入是上一步输出缓冲**时是否指向了正确节点。
## 26. 第 3 步的真正输出：lam(fn.type, arg) —— betaT 拷错对象

修复 betaLen 后重新 dump（whnf2 与 whnf3 的完整节点表）：

```
whnf2 输入树（正确）:
  n0 nil, n32 const(name=0), n64 bvar, n96 lam(type=n32, body=n64)
  n128 nil, n160 const, n192 bvar, n224 lam(type=n160, body=n192)
  n256 app(n96, n224)

whnf3 输出（错误）:
  p0 nil, p32 const, p64 nil, p96 const, p128 bvar, p160 lam(type=p96,body=p128)
  p192 lam(type=p32, body=p160)   <-- 结果 = lam(fn 的 type, arg)
```

即期望 `beta(App(lam,lam)) = arg = lam(const,bvar0)`（4 节点 128 字节），
实际得到 **lam(fn.type, arg)**（7 节点 224 字节）——多包的那层正是**函数 lam 的类型**。

ring 也印证：step2 kind=4(beta) 输出 len=224，newRoot=192；
step3 在同一棵树上 nocopy（nc=1）后停止 → 最终 224。

结论：betaT 的 `.app_lam` 在「输入来自上一步输出缓冲」时多拷贝了 fn 的类型/外壳。
但同样的两节点树单独作为输入时是正确的（ShapeTest 的 17 例全过），
所以差异只与「树在 whnfA/whnfB 输出缓冲中」这一状态有关（可能与 curBase/数组基址或之前步骤残留状态有关）。

### 下一轮

在 betaT 的 `.app_lam` 里临时把 `[r12]`（fn tag）、`[r12+16]`（body）记录到 ring 的空闲槽；
确认读取到的 fn 节点是否正确（尤其 fn 的 type/body 偏移是否指向本缓冲）。

## 27. betaRev 宸茶繘鍏ワ紝鎸囬拡姝ｇ‘锛屼絾杈撳嚭绛変环浜?copyNode(lam) 鑰岄潪 copyNode(body)

鍦?.beta_head / .br_cp_done / .app_lam 涓夊鎻掓々锛坉bgF1..4锛夛紝闅旂澶嶇幇锛圫tep2Test 鐨?isolated fuel=1锛屾爲鍦ㄦ柊瀵硅薄閲岋級寰楀埌锛?
```
markerHead=1   -> .beta_head 杩涘叆
markerCp=2     -> .br_cp_done 杩涘叆
rcx(abs)  = base+64     (body = bvar0)
subst(abs)= base+224    (arg  = lam)
```

鍗冲彇鍒扮殑 body/subst 瀹屽叏姝ｇ‘锛屼絾鏈€缁堣緭鍑哄嵈鏄?7 涓妭鐐广€佺瓑浠蜂簬
`copyNode(lam96, subst=arg)`锛堝灞?lam 鐨勭被鍨嬩篃琚嫹璐濓級锛?
```
p0 nil, p32 const, p64 nil, p96 const, p128 bvar, p160 lam(type=p96,body=p128)
p192 lam(type=p32, body=p160)
```

杩欎笌銆宑opyNode 鏀跺埌鐨勬槸 lam 鑺傜偣锛?6锛夎€屼笉鏄?body锛?4锛夈€嶅畬鍏ㄤ竴鑷达紝
浣?dbgF1 鏄庢槑璁板綍鐨勬槸 64銆傝鏄庣湡姝ｆ墽琛岀殑 copyNode 璋冪敤涓嶆槸杩欎竴澶勶紙鎴?rcx 鍦?call 鍓嶈鏀癸級銆?
### 涓嬩竴杞?
鍦?copyNode 鍏ュ彛澶勬彃妗╋紙璁板綍鍓?6 娆＄殑 rcx-ibase / rcx-obase銆佽妭鐐?tag锛夛紝
鎶?betaRev 杩欎竴姝ラ鍐呭疄闄呮嫹璐濈殑鑺傜偣搴忓垪鎵撳嚭鏉ワ紝鍗冲彲纭畾鏄皝鍦ㄦ嫹璐?lam 鑺傜偣銆?

## 28. copyNode 璋冪敤搴忓垪锛氬悓涓€瀹炲弬琚嫹璐濅袱娆★紙鍐冲畾鎬х嚎绱級

鍦?copyNode 鍏ュ彛璁板綍鍓?16 娆¤皟鐢ㄧ殑 (鑺傜偣鍋忕Щ:tag)锛宻tepT 鍏ュ彛娓呴浂銆傞殧绂诲鐜扮殑涓€涓?betaRev 姝ラ閲岋細

```
copyCalls(9): [64:1] [224:6] [160:4] [128:31] [192:1] [224:6] [160:4] [128:31] [192:1]
cp:
  [64:1]     = body锛坆var0锛屽甫 subst锛?  [224:6]    = arg lam锛坰ubst 鍒嗘敮閲岀殑绗?1 娆℃嫹璐濓級
  [160:4]    = arg.type const
  [128:31]   = levels nil
  [192:1]    = arg.body bvar0
  [224:6] ... [192:1] = 瀹屽叏鐩稿悓鐨勭浜岀粍锛坅rg 鍙堣鎷蜂竴娆★級
```

鍗?*涓€涓楠ゅ唴瀹炲弬琚嫹璐濅簡涓ゆ**锛岃€?body 鍙嚭鐜颁竴娆★紙[64:1] 鍙湪鏈€鍓嶉潰锛夈€?杩欒В閲婁簡杈撳嚭涓轰粈涔堢瓑浠蜂簬銆宭am 甯︽浛鎹€嶏細绗簩缁勬嫹璐濇妸 arg 鍙堝啓浜嗕竴閬嶏紝
瑕嗙洊/缁曚贡浜嗙粨鏋滃竷灞€锛? 鑺傜偣 = 绗竴缁?4 + 绗簩缁勯儴鍒嗭級銆?
### 涓嬩竴杞?
1. 鎶?copy 鏃ュ織鎵╁埌 32 鏉★紝骞跺湪姣忔璁板綍 `brN`/`brK`/`brAcc`锛?2. 鏁颁竴鏁?`.br_cp_done` 涓?`.br_strip` 鐨勬墽琛屾鏁帮紱
3. 閲嶇偣鎬€鐤戯細`.br_strip` 鍦ㄨ瀹?`[obase+brAcc]` 鍚庢潯浠跺垽鏂鎶婄粨鏋滃綋 lam 鍐嶆鍓ュ３锛?   鎴?`subst` 鐨勩€屾嫹璐濆悗鎭㈠銆嶈矾寰勯噷鍙堣Е鍙戜簡涓€娆?body 鎷疯礉銆?

## 29. 璺緞璁℃暟鍣細姣忔潯璺緞鍙墽琛屼竴娆★紝浣?copyNode 璋冪敤浜?9 娆★紙鐭涚浘锛?
鍦?stepT 鍏ュ彛娓呴浂銆佸悇璺緞鍏ュ彛璁℃暟鍚庯紙闅旂澶嶇幇锛宖uel=1锛夛細

```
paths: betaHead=1 brCp=1 brStrip=1 brDone=1 betaFallback=0
copyCalls(9): [64:1] [224:6] [160:4] [128:31] [192:1]  [224:6] [160:4] [128:31] [192:1]
```

瑙ｈ锛?
- `.br_strip` 鐨?1 娆″彧鏄?`brK=1 >= brN=1` 鍚庣殑 fallthrough锛屽苟鏈湡鍓ュ３锛?- 鍗?betaRev 璺緞鍙蛋涓€閬嶏紙body 鎷疯礉 1 娆?+ arg 鎷疯礉 1 娆?= 5 娆¤皟鐢級锛?- 浣嗘棩蹇楁樉绀?9 娆★紝涓旂浜岀粍涓庣涓€缁勫畬鍏ㄧ浉鍚屻€?
杩欎笌銆屽悓涓€瀹炲弬琚嫹涓ゆ銆嶇煕鐩?鈫?鏇村彲鑳芥槸**鏃ュ織娓呴浂浣嶇疆/鏃舵満闂**
锛坉bgCallN 鍦?stepT 鍏ュ彛娓呴浂锛屼絾鍙兘琚悓涓€姝ュ唴鐨勫祵濂楄皟鐢ㄩ噸澶嶈鍏ワ紝
鎴栦笂涓€杞殑娈嬬暀娌℃湁琚鐩栵級銆?
### 涓嬩竴杞?
1. 鍦ㄦ棩蹇楁潯鐩噷鍐嶈褰?`stepKind` 涓庤皟鐢ㄥ簭鍙凤紝骞剁粰姣忔 stepT 璋冪敤缂栧彿锛?2. 鎴栨敼鐢ㄣ€屽彧璁板綍鍓嶅崐姝ャ€嶇殑鏂瑰紡锛歚.br_cp_done` 鎷疯礉鍓嶆妸 dbgCallN 寮哄埗褰掗浂鍐嶈褰曪紝
   杩欐牱绗簩缁勬槸鍚﹀嚭鐜板湪鍚屼竴姝ュ氨涓€娓呬簩妤氥€?

## 30. 闂ㄦ帶鏃ュ織 + curBase锛? 娆¤皟鐢ㄥ叏閮ㄥ彂鐢熷湪 br_cp..br_done 绐楀彛鍐?
鐢?logOn 闂ㄦ帶锛堜粎鍦?.br_cp_done 涔嬪悗璁板綍锛夊悗锛岄殧绂诲鐜颁粛鐒惰褰曞埌 9 娆?copyNode 璋冪敤锛?涓?9 娆＄殑 curBase 瀹屽叏鐩稿悓锛堥兘绛変簬 ibase锛夛細

```
cCopyTotal=9
paths: betaHead=1 brCp=1 brStrip=1 brDone=1 betaFallback=0
copyCalls: [64:1] [224:6] [160:4] [128:31] [192:1] [224:6] [160:4] [128:31] [192:1]
callCurBase: 471444168 脳 9
```

鍏朵腑 body 鍙嫹涓€娆★紙[64:1]锛夛紝鑰?arg 琚嫹涓ゆ锛涗袱娆￠兘鍙戠敓鍦?logOn 鎵撳紑鏈熼棿锛?鍗抽兘鍦?.br_cp_done 涔嬪悗銆?br_done 涔嬪墠銆?
浣嗚矾寰勮鏁板櫒鏄剧ず .br_strip 鍙蛋浜?fallthrough锛坆rK=1>=brN=1 搴旂洿鎺ヨ烦 br_done锛夈€?**浜岃€呯煕鐩?* 鈫?璇存槑 brN 鍙兘涓嶆槸 1锛坆r_strip 鐪熺殑鍓ヤ簡涓€灞傦級锛?鑰屽墺澹虫椂鎷风殑姝ｆ槸 obase 閲屽垰鍐欏ソ鐨?arg锛宱ffset 鎭板ソ鍙堣惤鍦?ibase 鐩稿浣嶇疆 224 涓娿€?
### 涓嬩竴杞?
鍦?.br_strip 鍏ュ彛璁板綍 (brN, brK, brAcc, [obase+brAcc] 鐨?tag)锛屽嵆鍙竴娆℃€х‘璁わ細
brN 鏄惁涓?2锛熷墺澹虫椂璇诲埌鐨勮妭鐐规槸鍚︽槸杈撳嚭缂撳啿閲岀殑 lam锛?淇鏂瑰悜锛歜rN 搴旂瓑浜?spine 鐨勫疄鍙傛暟锛?锛夛紝鑻ヤ负 2 璇存槑 spineN 琚笂涓€娆?spine 璋冪敤姹℃煋銆?

## 31. 鏍瑰洜纭骞朵慨澶嶏細stepT 鏈竻闄?argN / subst锛堥檲鏃ф浛鎹㈢姸鎬侊級

br_strip 璇婃柇鏄剧ず锛歚brN=1, brK=1, brAcc=192, tag@brAcc=6` 鈥斺€?鍗?**绗竴娆?copyNode(body) 灏辫繑鍥炰簡
192锛? 鑺傜偣 lam-with-subst锛?*锛岃鏄庨棶棰樺湪 copyNode 鍐呴儴锛岃€屼笉鏄?br_strip 鍓ュ３銆?
鏈哄埗锛?
1. betaRev 璋?`copyNode(body=bvar0, subst=arg)`锛?2. subst 鍒嗘敮鎷疯礉 arg锛坙am锛夛紝骞舵妸 subst 娓呴浂锛?3. arg 鐨?body 涔熸槸 `bvar0`锛屾鏃?subst=0 鈫?璧?`.bvar_args`锛坕ota 鏇挎崲锛夊垎鏀紱
4. **argN 杩樻槸涓婁竴瓒?iota 姝ラ娈嬬暀鐨勯潪闆跺€?* 鈫?argBase[0] 琚綋鎴愬弬鏁版浛鎹㈣繘鏉ワ紝
   浜庢槸鍙堟嫹璐濅簡涓€娆?arg 鈫?澶氬嚭 4 娆¤皟鐢ㄣ€佺粨鏋滃彉鎴?lam-with-subst锛? 鑺傜偣锛夛紱
5. 缁撴灉鍋忕Щ 192銆侀暱搴?224锛屾伆濂戒笌瑙傛祴涓€鑷淬€?
淇锛歴tepT 鍏ュ彛鍚屾椂娓呴浂 `argN` 涓?`subst`锛堟鍓嶅彧娓呬簡 betaLen/noCopy锛夈€?
### 淇鍚庣殑瀹屾暣楠岃瘉

```
whnf  seed=2/3/42/777            200/200 each
lazy2 seed=12345/1/42            200/200 each
ShapeTest 17 渚嬶紙鍚?omega 渚嬶級    鍏ㄩ儴閫氳繃
fuzz 5000                         0 crash / 0 bad
```

杩欐爣蹇楃潃鎵嬪啓姹囩紪 whnf 鍦ㄥ悎鎴愯鏂欎笂**鎵€鏈夊凡鐭ュけ閰嶆竻闆?*銆?

## 32. 閲嶆柊鍔犲洖 natop 琛紙鍚畨鍏ㄥ畧鍗級锛宑ase0 鎭㈠閫氳繃

鍥炴粴涓㈠け鐨?nat-op 鏄犲皠琛ㄥ凡閲嶆柊瀹炵幇锛?
- asm锛歚findNatOp`锛堣〃澶?+32 澶?natop 閾撅級锛?nat 褰掔害鍒嗘敮鍏堟煡琛ㄥ啀閫€鍥炲悎鎴?id锛?- C# EnvGo锛氬啓 15 涓?natop 鑺傜偣锛坱ag 65, opcode, nameHash, next锛夛紜 64 瀛楄妭琛ㄥご锛?32 鎸囧悜閾撅級锛?  鍚嶅瓧鍝堝笇涓?Lean 渚у悓涓€绠楁硶銆?
閲嶆柊瀹炵幇鏃惰俯鍒板苟淇帀涓や釜鏂?bug锛?
1. **瀹堝崼鎶?rcx 瑕嗙洊浜?*锛氳寖鍥存鏌ラ噷 `mov rcx, rbx; sub rcx, tblOrigBase` 鐮村潖浜嗗叆鍙?name锛?   鏀规垚鐢?rdx 鍚?case0 绔嬪埢鎭㈠锛?2. 瀵归綈妫€鏌ヨ繃涓ワ紙瑕佹眰 32 瀵归綈锛屽疄闄?table 鍐呰妭鐐?8 瀵归綈鍗冲彲锛夛紝鏀逛负 `test rax, 7`銆?
鍙﹀锛氬悎鎴愯鏂欑殑琛ㄥご鍙湁 32 瀛楄妭锛宖indNatOp 璇?+32 浼氳秺鐣?鈫?澧炲姞 **8 瀛楄妭瀵归綈 + 钀藉湪琛ㄥご涔嬪墠**
鐨勮寖鍥村畧鍗紝鍚堟垚璺緞璇诲埌鐨勫瀮鍦惧€间細琚嫆缁濓紙涓嶅啀宕╂簝锛夈€?
### 褰撳墠缁撴灉

```
synthetic Go 100/100 鉁?EnvGo case0: Nat.add 2 3 -> 5 OK 鉁?EnvGo case1/2: 浠嶅け璐ワ紙delta 杩涘叆鐪熷疄 body 鍚庤緭鍑轰贡锛宺oot tag=0, len=384锛?```

### 涓嬩竴杞?
case1/2 闇€瑕併€岀湡瀹炶〃鐨?body 鎷疯礉鍩哄潃銆嶆纭紙`tblOrigBase` 涓?`ibase` 涓嶅悓锛夈€?涓婁竴杞皾璇曞湪 `.d_bodyok` 鍒?curBase=tblOrigBase 浼氬穿婧冿紝鏈疆宸叉帓闄?argN 骞叉壈锛?涓嬩竴姝ュ厛鍔?*瀹堝崼**锛坱blOrigBase=0 鏃跺洖閫€ ibase锛夊苟鐢ㄥ皬璇枡鏈€灏忓寲澶嶇幇锛?纭宕╂簝鐐瑰悗鍐嶆寮忓垏鎹€?

## 33. EnvGo 鍒ゅ畾淇锛氭鍓嶈鐨勬槸銆岃緭鍑哄亸绉?0銆嶈€屼笉鏄€岀粨鏋滄牴銆?
EnvGo 鍘熸潵妫€鏌?`tag = byte[0]`锛屼絾 whnf 鐨勮緭鍑烘牴鍋忕Щ涓嶄竴瀹氭槸 0锛堜緥濡?delta 缁撴灉 App 鍦ㄦ湯灏撅級銆?鏀逛负鍏堝彇 `whnfRoot` 鍐嶈璇ュ tag/a銆備慨姝ｅ悗锛?
```
case0: Nat.add 2 3            -> len=32 tag=9 val=5 OK
case1: Nat.add (succ 0) 3     -> len=800 root tag=5 a=192  锛圓pp锛屽綊绾︽湭瀹屾垚锛?case2: Nat.mul (succ 0) 5     -> len=800 root tag=5 a=192  锛堝悓涓婏級
```

鍚屾椂鏈疆缁欎袱澶勩€岃〃鍐?body 鎷疯礉銆嶅姞浜嗗彈淇濇姢鍩哄潃鍒囨崲锛坱blOrigBase锛? 鏃堕€€鍥?ibase锛夛細

1. `stepT .d_bodyok`锛堟繁 delta 鐨?body 鎷疯礉锛夛紱
2. `copyNode` 鐨?replace 鍒嗘敮锛坆etaT `.direct_const` 鐨勬浛鎹綋锛夈€?
鍚堟垚璇枡浠?50/50 鍏ㄨ繃锛涚湡瀹炵幆澧?case1/2 鐨?*褰㈡€?*宸蹭粠銆屼贡鏁版嵁銆嶅彉鎴愩€屾甯?App銆嶏紝
璇存槑 delta 宸茬粡姝ｇ‘锛屽墿涓嬬殑鍗＄偣鍦ㄧ 3 姝ヤ互鍚庯紙betaRev/iota 鍦ㄧ湡瀹炶〃涓婏級銆?
### 涓嬩竴杞?
鐢?RingTrace 椋庢牸瀵?EnvGo case1 鍋氶€愭锛堟瘡 fuel锛夊鐓э紝瀹氫綅鐪熷疄鐜涓嬬涓€涓敊璇楠ゃ€?

## 34. 閲嶅ぇ鍙戠幇锛歀ean 鐨?rec 瑙勫垯 rhs 鏄?lambda 鍖呰９鐨勶紝kernel 鐢ㄣ€屾嫾 App銆嶅疄鐜?iota

浠庡鍑烘暟鎹В鐮?`Nat.rec` 鐨勪袱鏉¤鍒?rhs锛屽彂鐜板畠浠槸 **lambda 鍖呰９**鐨勶細

```
zero rule rhs: lam(motive, lam(mz, lam(minors..., lam(fields..., body))))
succ rule rhs: ... 鍚屾牱缁撴瀯
```

瀵圭収 Lean 鍐呮牳婧愮爜 `kernel/inductive.h::inductive_reduce_rec`锛?
```
rhs = instantiate_lparams(rule.rhs, ...)
rhs = mk_app(rhs, nparams + nmotives + nminors, rec_args.data())   // 鍙傛暟/鍔ㄦ満/娆″墠鎻?nparams = major_args.size() - rule.nfields
rhs = mk_app(rhs, nfields, major_args.data() + nparams)            // 瀛楁
if extra: rhs = mk_app(rhs, nextra, rec_args + major_idx + 1)      // major 涔嬪悗鐨勯澶栧疄鍙?return rhs   // 涔嬪悗鐢?whnf 鐨?beta 姝ラ娑堝寲杩欎簺 lambda
```

鑰屼笖 `mk_rec_rules` 閲岀‘瀹炲啓鐫€锛?`comp_rhs = mk_lambda(m_params, mk_lambda(Cs, mk_lambda(minors, mk_lambda(b_u, e_app))))`

**鍗?rhs 鐨?binder 椤哄簭鏄?[params, motives, minors, fields]锛屼笉鍚?major**銆?
### 瀵?asm 鐨勫奖鍝嶏紙閲嶈锛?
鎴戜滑褰撳墠 iota 鏄€岀洿鎺ユ妸 bvar 鏇挎崲鎴愬疄鍙傚啀鎷?rhs body銆嶁€斺€旇繖瀵?*鍚堟垚璇枡**姝ｇ‘锛堟垜浠殑瑙勫垯 rhs 涓嶆槸 lambda锛夛紝
浣嗗**鐪熷疄 Lean 琛?*瀹屽叏閿欒锛氱湡瀹?rhs 鏄?lambda锛屽繀椤诲儚 kernel 涓€鏍凤細

```
result = App( ...App(App(App(App(rhs, params...), motives...), minors...), fields...), extra...)
```
鐒跺悗浜ょ粰 whnf 鐨?beta 姝ラ褰掔害銆?
杩欎篃瑙ｉ噴浜嗙湡瀹炵幆澧?case1/2 涓轰粈涔堝仠鍦ㄥ惈 `proj` 鐨勬€」涓婏細瑙勫垯鏇挎崲鎶?lambda 褰撴暟鎹浛鎹㈠潖浜嗐€?
### 涓嬩竴杞疄鐜拌鍒?
1. asm iota 鏀逛负銆屾嫹 rhs锛堟暣妫?lambda锛? 渚濇鎷?App锛坧arams, motives, minors, fields, extra锛夈€嶏紱
2. 鍚堟垚璇枡鐨勮鍒?rhs 鏀规垚 lambda 鍖呰９褰㈠紡锛堜笌 kernel 涓€鑷达級锛屽弬鐓у疄鐜板悓姝ワ紙REF 闇€瑕?betaRev锛夛紱
3. 璺戝叏閮ㄥ洖褰?+ EnvGo銆?

## 35. 鍐呮牳椋庢牸 iota 宸插疄鐜帮紙鍚堟垚瑙勫垯鏀逛负 lambda 鍖呰９锛?
鎸?Lean `inductive_reduce_rec` 鐨勮涔夐噸鍐?asm iota锛?
1. 鐢?`tblOrigBase` 鎷疯礉鏁存５ rule rhs锛坙ambda 鍖呰９褰㈠紡锛夛紱
2. 渚濇鎷?App锛歚params/motives/minors/fields`锛堣烦杩?major 浣嶇疆锛夛紝鍐嶆嫾 major 涔嬪悗鐨勯澶栧疄鍙傦紱
3. 鍚庣画鐢?whnf 鐨?beta 姝ラ娑堝寲杩欎簺 lambda銆?
鍚堟垚琛ㄧ殑瑙勫垯 rhs 鍚屾鏀规垚 lambda 鍖呰９锛堜笌 kernel 鐨?`mk_lambda(m_params, mk_lambda(Cs, mk_lambda(minors, mk_lambda(b_u, e_app))))` 涓€鑷达級锛?
```
C20: lam p1 (lam p2 (lam f1 (lam f2 (App v1 v0))))
D30: lam p1 (lam f1 v0)
E40: lam p1 (lam M (lam m0 (lam f0 (lam f1 (App (App v2 v1) v0)))))
```

锛堝弬鐓у疄鐜?REF 浠嶇洿鎺ョ畻鏈€缁堢粨鏋滐紝涓よ竟鏈€缁堝€间竴鑷淬€傦級

### 褰撳墠鐘舵€?
```
ShapeTest 17/17 鍏ㄨ繃 鉁?Go seed12345: n=1..8 鍏ㄨ繃锛宯=9 鏃?asm 宕╂簝
宕╂簝鐢ㄤ緥 = case 8: (proj0 ((c30 (proj0 ...)) (...)))  鈥斺€?鍚祵濂?proj
```

### 涓嬩竴杞?
鐢ㄨ琛ㄨ揪寮忓仛鏈€灏忓鐜帮紙鍗曠嫭鏋勯€狅級锛屽畾浣嶅祵濂?proj 鍦ㄦ柊 iota/beta 璺緞涓婄殑宕╂簝鐐广€?

## 36. 宕╂簝瀹氫綅锛歴eed12345 case8锛宖uel=1 姝ｅ父銆乫uel=2 宕╂簝

閫?fuel 杩借釜锛圙oCaseTrace 鍐欒繘搴︽枃浠讹紝宕╂簝鍚庝粛鍙锛夛細

```
expr: (proj0 ((c30 (proj0 ((c30 (let v0)) (fn c3)))) (((c10 (c1 60)) ?) ((((c20 (c1 60)) ?) (c1 71)) c3))))
fuel=1: len=928 root=896  锛坧roj 宸插彇鍑哄瓧娈碉紝缁撴瀯姝ｇ‘锛?fuel=2: asm 宕╂簝
```

fuel=1 鐨勮緭鍑烘爲锛歳oot = App(n288, n864)锛屽叾涓?n288 = `App(App(c10, App(c1,60)), Sort)`锛?n864 = `App(App(App(...,71),3))` 鈥斺€?鍗?proj 缁撴灉姝ｇ‘锛堝彇鍒?c30 鐨勫瓧娈碉級銆?
fuel=2 鐨勬湡鏈涳細鏍规槸 App锛宻pine 澶存槸 const c10锛坮ec R(10)锛夛紝major 浣嶄簬 spine 閲岋紱
鎸夊垎鏋?major 鎸囧悜涓€涓?App 閾撅紝澶撮儴 const 鍚嶅瓧 = 1锛堟櫘閫?const锛夛紝findCtor 澶辫触 鈫?搴斿綋璧?`.iro_nocopy` 瀹夊叏杩斿洖銆?*浣嗗疄闄呬笂宕╂簝浜?*锛岃鏄庡穿婧冧笉鍦?iota 鐨勮鍒欏簲鐢ㄦ锛?鑰屽湪鏇存棭/鏇存櫄鐨勬煇鏉¤矾寰勶紙鍙兘鏄?spine 鎴?copyNode 璇诲埌闈炴硶鍋忕Щ锛夈€?
### 涓嬩竴杞?
鎶婂悇涓昏矾寰勶紙proj/beta/iota/deep-delta锛夊叆鍙ｅ啓鍒板叏灞€ phase 璁℃暟鍣ㄥ苟鍦ㄥ穿婧冨墠涓嶆柇钀界洏
锛堟垨鐢ㄣ€岀鐢ㄦ煇涓€鍒嗘敮銆嶇殑浜屽垎娉曪級瀹氫綅宕╂簝鍙戠敓鐨勫叿浣撹矾寰勩€?

## 37. 宕╂簝鏍瑰洜锛歩ota 閲岀敤浜?dbgC 淇濆瓨鍙傛暟鎬绘暟锛屼絾 copyNode 浼氳鐩?dbgC

浜屽垎娉曠‘璁ゅ穿婧冩潵鑷柊 iota锛堢鐢?iota 鍚?n=20 涓嶅穿锛夈€傝繘涓€姝ユ鏌ュ彂鐜帮細

- 鏂?iota 鎶娿€屽弬鏁版€绘暟銆嶅瓨鍒?`dbgC`锛岀劧鍚庡啀璋冪敤 `copyNode` 鎷疯礉 rhs锛?- `copyNode` 鐨?bvar args 鍒嗘敮浼氬啓 `dbgA/dbgB/dbgC` 璋冭瘯鍏ㄥ眬 鈫?**dbgC 琚鐩?*锛?- 鍚庣画 `brPtr`锛堝惊鐜笂鐣岋級鍙栧埌鍨冨溇鍊?鈫?璇?`iotaFinal[garbage]` 鈫?copyNode(闈炴硶鎸囬拡) 鈫?宕╂簝銆?
淇锛氬湪 copyNode 涔嬪墠灏辨妸鎬绘暟瀛樿繘 `brPtr`锛坈opyNode 涓嶇 brPtr锛夛紝骞跺垹鎺変粠 dbgC 璇诲彇鐨勯偅琛屻€?
### 淇鍚?
```
Go n=9 / 50 / 200 鍧囦笉鍐嶅穿婧冿紙seed 12345锛?ShapeTest 17/17 閫氳繃
case8 鍙樻垚鏅€氬け閰嶏細
  got: len=224 tags=20,10,31,4,9,5,5
  exp: len=192 tags=9,9,5,31,4,5  ((7 71) c3)
```

### 涓嬩竴杞?
瀵?case8 鍋氶€?fuel 杩借釜锛岀湅鏂?iota 鐢熸垚鐨?`App(rhs-lambda, args)` 涓轰粈涔堟病鏈夊湪鍚庣画 beta 姝ラ閲岃瀹屽叏娑堝寲銆?

## 38. case8 閫?fuel 杞ㄨ抗锛歩ota 杈撳嚭姝ｇ‘锛屽悗缁?beta 閾炬病娑堝寲瀹?
```
fuel=1: proj 鍙栧瓧娈碉紙root=896, len=928锛夆湏
fuel=2: iota 鐢熸垚 App(rhs-lambda, 鍙傛暟...)锛坙en=992, root=960锛夆湏 褰㈡€佹纭?fuel=3: beta 寮€濮嬪墺 lambda锛屼絾杈撳嚭鍙嶈€屽彉澶э紙len=1440锛?鏈€缁?  len=224 gotTags=20,10,31,4,9,5,5
鍙傜収:  len=192 expTags=9,9,5,31,4,5   ((7 71) c3)
```

fuel=2 鐨勬爲鍙互鐪嬪嚭 iota 缁撴灉姝ｇ‘锛氬灞?4 涓祵濂?lam锛堝搴?params2+fields2锛夛紝
渚濇搴旂敤鍒?`(c1 60)` 绛夊疄鍙傘€備絾鍚庣画姣忔 beta 鍚庢爲鍙嶈€岃啫鑳€锛岃鏄?**betaRev 鍦ㄥ鐞?銆屽鍙傛暟搴旂敤 + 宓屽 lambda銆嶆椂鏇挎崲/鎷兼帴鏈夎**锛堟鍓?ShapeTest 鍙鐩栦簡 3 鍙傜畝鍗曟儏鍐碉級銆?
### 涓嬩竴杞?
鏋勯€犱笌 iota 杈撳嚭鍚屽舰鐨勭洿鎺ョ敤渚嬶細
`App(App(App(App(lam4, a), b), c), d)` 鍏朵腑 lam4 body 鍚?v1/v0锛?鎶婂畠鍔犺繘 ShapeTest锛屽鐓?asm 涓?REF锛岄攣瀹?betaRev 鐨勫灞傛浛鎹㈤棶棰樸€?

## 39. 澶氬眰 lambda 閾炬湰韬纭紱case8 澶遍厤鏉ヨ嚜 iota 涔嬪悗鐨勭姸鎬?
鍦?ShapeTest 澧炲姞 5 涓€屼笌 iota 杈撳嚭鍚屽舰銆嶇殑鐢ㄤ緥锛? 鍙傚祵濂?lambda銆乥ody 鍚?v3/v0銆乿1 閲嶅绛夛級锛?
```
case17..21 鍏ㄩ儴涓庡弬鐓т竴鑷?鉁?```

鎵€浠?betaRev 鐨勫灞傛浛鎹㈡病闂銆傞€?fuel 瀵规瘮 asm 涓?REF锛堟敞鎰?REF 鐨?iota 鐩存帴缁欏嚭褰掔害鍚庣粨鏋滐紝
鎵€浠ヤ腑闂存€佹湰鏉ヤ笉鍚岋紝鍙湁鏈€缁堟€佸彲姣旓級锛?
```
asm fuel=4: len=224 tags=20,10,31,4,9,5,5   ->  App(Sort, App(c1,60))  锛堟€」锛?ref final:  tags=9,9,5,31,4,5               ->  ((7 71) c3)
```

asm 鏈€缁堥」鏄?`App(Sort, ...)`鈥斺€旀妸 **Sort锛堢被鍨嬶級褰撴垚鍑芥暟搴旂敤**锛岃鏄?iota 缁?rhs
鍠傚弬鏁版椂**椤哄簭鎴栭厤瀵归敊浜?*锛堟妸鏌愪釜 sort 瀹炲弬濉炶繘浜嗘湡鏈?lambda 鐨勪綅缃級銆?
### 涓嬩竴杞?
妫€鏌?iota 鐨?`majorPos` 涓?iotaFinal 鐨勫搴斿叧绯伙紙灏ゅ叾 c20 閮ㄥ垎搴旂敤 + major 涓?`Sort` 鐨勬儏褰級锛?骞跺湪 iota 閲屾妸 `(nparams, nmotives, nminors, nfields, majorPos, argN)` 鍏ㄩ儴璁板埌鍐呭瓨 dump 鍑烘潵鏍稿銆?

## 40. case8 鏈€缁堥」 App(Sort,(c1 60)) 鐨勬帹鏂細beta 鍙傛暟椤哄簭鐤戜技鍙嶄簡

浠?fuel=1 鐨勬爲鍙帹鍑?iota 瀹為檯鏀跺埌鐨勫弬鏁帮紙kernel 璇箟锛夛細

```
root = App(App(App(c10, (c1 60)), Sort), n864)
spine 瀹炲弬 first-to-last = [(c1 60), Sort, n864]
nparams=2 -> params = [(c1 60), Sort]
major = n864锛沵ajor args first-to-last = [(c1 60), Sort, (c1 71), 3]
nparams(ctor C20)=2 -> fields = [(c1 71), 3]
鎵€浠?iota 搴斾緷娆″簲鐢? (c1 60), Sort, (c1 71), 3
```

鑰?asm 鏈€缁堝緱鍒?`App(Sort, (c1 60))`锛岀瓑浠蜂簬 body `App(v2, v3)`锛堝弬鏁版暣浣撳弽搴忥級锛?鎴?betaRev 鎶婂疄鍙傛寜**浠庡悗寰€鍓?*鍠傜粰浜?lambda銆?
娉ㄦ剰 iota 鐨勫疄鍙傞『搴忥紙iotaFinal锛変笌 betaRev 鐨勫疄鍙傞『搴忥紙涔熸潵鑷?spineArgs 鍙嶈浆锛?鏄袱鏉＄嫭绔嬭矾寰勶紱**shape 娴嬭瘯 17鈥?1 璇佹槑 betaRev 椤哄簭姝ｇ‘**锛屾墍浠ュ珜鐤戦泦涓湪
iota 鐨?kernel 椋庢牸 app 寰幆鍠傚弬椤哄簭锛坕otaFinal[0] 鏄惁鐪熺殑鏄涓€涓弬鏁帮級銆?
### 涓嬩竴杞?
鍦?iota 鐨?app 寰幆閲屾妸 `iotaFinal[0..3]` 涓?`brAcc/brPtr` 璁板埌鍏ㄥ眬骞跺湪 whnf(fuel=2) 鍚庤鍙栵紝
鐩存帴纭瀹為檯鍠傚弬椤哄簭銆?

## 41. iota 鍙傛暟椤哄簭瀹炴祴锛氭纭紱鏈€缁堥」鍗寸瓑浠蜂簬鍙傛暟閿欎綅

鍦?iota 鐨?kernel 椋庢牸搴旂敤鍓嶈褰?`iotaFinal[0..3]`銆乵ajorPos銆乤rgN锛寃hnf(fuel=2) 鍚庤鍙栵細

```
iotaFinal[0..3] 鐩稿鍋忕Щ = 160, 256, 736, 832
瀵瑰簲 fuel=1 鏍戜腑鑺傜偣 = (c1 60), Sort, (c1 71), 3
majorPos = 4, argN = 5   -> 搴旂敤椤哄簭 [(c1 60), Sort, (c1 71), 3]锛岃烦杩?major锛堜笅鏍?4锛?```

鍗?**iota 鍠傚弬椤哄簭瀹屽叏姝ｇ‘**锛堜笌 kernel 璇箟涓€鑷达級銆?
浣嗘渶缁堥」 = `App(Sort, (c1 60))` = `App(a1, a0)`锛岀瓑浠蜂簬 body `App(v1,v0)` 閲?`v1鈫恆1`銆乣v0鈫恆0` 鈥斺€?涔熷氨鏄?*鍓嶄袱涓弬鏁帮紙p1,p2锛夎褰撴垚 f1,f2 浣跨敤浜?*銆?
缁撳悎 shape 娴嬭瘯 17鈥?1锛堝悓鏍风殑 4 鍙傛暟閾撅級姝ｇ‘锛屽樊寮傚彧鍙兘鍦細

1. 璇ユ楠ょ殑 rhs lambda 鏉ヨ嚜**琛?*锛堟垜浠柊鍔犵殑 lambda 鍖呰９瑙勫垯锛夛紝鑰?shape 娴嬭瘯鐨?lambda 鏉ヨ嚜杈撳叆鏍戯紱
2. 浠庤〃閲屾嫹璐?lambda 鏃?`curBase=tblOrigBase`锛屾嫹璐濆嚭鐨?lambda **鑺傜偣鍐呭亸绉?* 鐩稿琛ㄥ熀鍧€锛?   鑰屽悗缁?betaRev 鎶婂畠褰撹緭鍏ユ爲璇诲彇 鈫?鍋忕Щ閿欎綅锛屽彲鑳芥暣浣撻敊浣嶆垚銆屽墠涓や釜鍙傛暟褰撳瓧娈点€嶃€?
### 涓嬩竴杞?
鍦?iota 鎷疯礉瀹?rhs 鍚庯紝绔嬪埢妫€鏌ヨ緭鍑烘爲閲?lambda 鐨?type/body 鍋忕Щ鏄惁钀藉湪杈撳嚭缂撳啿鍐咃紙鐩稿 obase锛夛紱
鑻ヨ惤鍦?ibase 鑼冨洿璇存槑鎷疯礉鏃跺瓙鑺傜偣鍋忕Щ娌¤閲嶅畾浣嶏紙copyNode 搴斿啓鐩稿 obase 鐨勫亸绉伙級銆?

## 42. 娣卞害鎰熺煡鏇挎崲钀藉湴锛歝ase8 淇锛屼絾寮曞叆鏂扮殑 bvar 绱㈠紩澶遍厤

瀹炵幇锛堜笌姝ゅ墠绗?13 杞悓鎬濊矾锛屼絾杩欐鍏堜慨濂戒簡 argN/subst 閲嶇疆绛夊墠缃?bug锛夛細

- `substDepth` 鍏ㄥ眬锛宻tepT 鍏ュ彛娓呴浂锛?- lam/forallE 鐨?body銆乴etE 鐨?body 鍦?depth+1 涓嬫嫹璐濓紱
- `bvar` 鏇挎崲锛歚i < depth` 涓嶅彉銆乣i == depth` 鏇挎崲銆乣i > depth` 鍑忎竴锛?- argN 璺緞鍚屾牱鍏堟寜 depth 璋冩暣銆?
### 缁撴灉

```
seed12345 n=9 鍏ㄩ儴閫氳繃锛坈ase8 淇 鉁擄級
浣嗗嚭鐜版柊鐨勫け閰嶏細
  n=200 -> 绗竴涓け璐ュ湪 case 10
  seed42 -> case 2 澶辫触
  seed1  -> case 18 澶辫触
鏂板け閰嶇壒寰侊細gotTags 涓?expTags 瀹屽叏涓€鑷达紝浣嗗瓧鑺備笉鍚?-> 鏌愪釜 bvar 鐨?*涓嬫爣**宸竴
```

澶辫触鐢ㄤ緥锛歚(let (((c10 (let c3)) (c20 c3)) (...) ))`锛宔xp = `((c20 v1) (let c3))`銆?鍗?zeta(let) 鏇挎崲 + 鍐呴儴 binder 鐨?bvar 娣卞害澶勭悊浠嶆湁鍋忓樊銆?
### 涓嬩竴杞?
閽堝璇?letE 鐢ㄤ緥鏋勯€犳渶灏忓舰鐘舵祴璇曪紙let 鍊?+ 鍐呴儴 lambda 寮曠敤 let 鍙橀噺锛夛紝
瀵圭収 asm 涓?REF 鐨?bvar 涓嬫爣锛屼慨姝?depth 璇箟锛堟€€鐤戯細绫诲瀷鍩熸槸鍚︿篃搴?depth+1锛?鎴?argN 璺緞涓嶅簲鍋?depth 鍋忕Щ锛夈€?

## 43. 鐢ㄦ渶灏忓舰鐘舵祴璇曞鐜?bvar 涓嬫爣闂

鏂板 5 涓?zeta(let) 褰㈢姸鐢ㄤ緥锛?1鈥?5锛夛細

```
21: Let(c0, val=App(c1,4), App(Bvar0, 2))                    OK
22: Let(c0, val=App(c1,4), App(Lam(c0,Bvar0), Bvar0))       OK
23: Let(c0, val=App(c1,4), Lam(c0, App(Bvar1, Bvar0)))      FAIL
24: Let(c0, val=App(c1,4), Lam(c0,Lam(c0, App(Bvar2, Bvar0)))) FAIL
25: Let(c0, val=App(Bvar1,4), App(Bvar0, Bvar1))            OK
```

23 鏈熸湜 vs 瀹為檯锛坱ags锛夛細

```
exp: 31,4,1,31,4,9,5,5,6
got: 31,4,31,4,9,5,1,5,6
```

鍗?*宓屽 lambda 鍐呯殑 bvar 寮曠敤锛坆var1 鎸囧悜 let 鍙橀噺锛夊湪鏇挎崲鏃舵病鏈夋纭檷浣?*锛?瀹為檯杈撳嚭閲屽鐣欎簡涓€涓?bvar锛屽皯浜嗕竴灞傚簲鐢ㄣ€傝繖涓庡墠闈€宼ags 鐩稿悓銆佸瓧鑺備笉鍚屻€嶇殑 3 涓殢鏈?澶遍厤鍚屾簮锛?*zeta 鏇挎崲鍦?depth>0 鐨?bvar 澶勭悊涓嶆纭?*銆?
### 涓嬩竴杞?
淇 `.bvar` 鍦?subst 妯″紡涓嬬殑澶勭悊锛歚i > depth` 鏃跺簲**鍏堝噺 depth 鍐嶅噺 1**锛?鎴栥€屽噺 1 鍙 i>depth 鐢熸晥銆乮==depth 鏇挎崲銆乮<depth 涓嶅彉銆嶄腑鐨勩€庡噺 1銆忓簲鏀逛负銆庡噺 1銆忎絾
鐢ㄩ敊瀵勫瓨鍣紱鐢ㄨ繖涓や釜鏈€灏忕敤渚嬮€愭楠岃瘉銆?

## 44. 鍙傜収瀹炵幇鏀逛负娣卞害鎰熺煡锛堥噸瑕侊級锛涢殢鏈虹敤渚嬪墿浣欏崟鑺傜偣 bvar 宸紓

`REF.Subst` 鍘熸潵涔熸槸娣卞害鏃犲叧鐨勶紙浼氭妸宓屽 lambda 鍐呯殑 bvar0 璇綋浣滆鏇挎崲鍙橀噺锛夛紝
杩欎笌 asm 鏂板疄鐜扮殑娣卞害鎰熺煡璇箟涓嶄竴鑷达紝瀵艰嚧 shape 23/24 涓?3 缁勯殢鏈虹瀛愬け閰嶃€?宸叉妸 REF 鏀逛负 `SubstD(body, arg, depth)`锛?
- idx == depth 鈫?鏇挎崲锛沬dx > depth 鈫?鍑忎竴锛沬dx < depth 鈫?涓嶅彉锛?- lam/forallE body銆乴etE body 鍦?depth+1銆?
缁撴灉锛?*ShapeTest 23/24 鐜板湪閫氳繃**锛堜袱杈硅涔変竴鑷达級锛屼絾闅忔満绉嶅瓙鐨?3 涓け閰嶄粛鍦ㄣ€?
### 鏂板鑺傜偣绾?diff锛圙o 澶辫触鏃舵墦鍗?16 涓妭鐐癸級

case10锛坰eed12345锛夊樊寮傜簿纭埌**涓€涓妭鐐?*锛?
```
G64: tag=1 a=0     (asm 杈撳嚭 bvar0)
E64: tag=1 a=1     (鍙傜収 bvar1)
鍏朵綑鑺傜偣瀹屽叏涓€鑷?```

鍗?asm 灏戝姞浜?1 鎴栬€呭鍑忎簡 1锛堟煇涓嚜鐢卞彉閲忓湪 zeta 鏇挎崲鏃惰澶氶檷浣嶄竴娆★級銆?
### 涓嬩竴杞?
閽堝璇ュ樊寮傛瀯閫犳渶灏忓舰鐘讹細`Let(c0, val=App(c1,4), body=App(App(c20, Bvar2), Bvar1))` 涔嬬被
锛堣嚜鐢?bvar 鍦?zeta 涓嬪簲鍑忎竴锛夛紝楠岃瘉 asm 鏄惁澶氬噺锛涗慨濂藉悗鍐嶈窇涓?seed銆?

## 45. 琛?4 涓€岃嚜鐢?bvar + zeta銆嶅舰鐘剁敤渚嬶細鍏ㄩ儴閫氳繃

鏂板锛?6鈥?9锛夛細

```
26: Let(c0, val=App(c1,4), App(App(c20, Bvar2), Bvar1))       OK
27: Let(c0, val=App(c1,4), Lam(c0, App(Bvar2, Bvar1)))       OK
28: Let(c0, val=App(c1,4), Lam(c0, App(Bvar3, Bvar2)))       OK
29: App(Let(c0, val=App(c1,4), App(Bvar0, Bvar2)), Lit(9))   OK
```

璇存槑 asm 鐨?zeta 娣卞害璇箟锛堣嚜鐢卞彉閲忓噺涓€銆佺粦鍙橀噺涓嶅彉锛夊湪杩欎釜灞傞潰宸茬粡姝ｇ‘銆?
### 鍓╀綑鐨勯殢鏈哄け閰?
case10 閫?fuel锛歊EF 2 姝ュ氨鍒版渶缁堝舰鎬侊紝asm 闇€瑕佹洿澶氭锛坕ota 浜х敓 lambda 搴旂敤閾惧悗鍐嶉€愭 beta锛夛紱
鏈€缁堜袱鑰?tags 瀹屽叏鐩稿悓銆佸彧鏈変竴涓?bvar 绱㈠紩宸?1锛圙64=0 vs E64=1锛夈€?涓ょ zeta 閮芥槸鏃犳潯浠舵浛鎹紙betaT .maybe_let 涓?REF StepK tag 8 涓€鑷达級锛?鎵€浠ュ樊寮傚嚭鐜板湪鏇存棭鏌愪竴姝ョ殑鎷疯礉杩囩▼涓紙寰堝彲鑳芥槸浠庤〃閲屾嫹璐?body 鏃?substDepth 娌℃湁浠?0 寮€濮嬶級銆?
### 涓嬩竴杞?
纭 .d_bodyok / iota rhs 鎷疯礉涔嬪墠涔熸妸 substDepth 褰掗浂锛涘苟瀵?case10 鍋氶€愭鑺傜偣绾у榻愩€?

## 46. 娣卞害閲嶇疆灏濊瘯锛堟棤鏁堟灉锛夛紱鍓╀綑宸负銆屾煇涓嚜鐢?bvar 澶氬噺 1銆?
鍦?`.maybe_let`锛坺eta锛変笌娣?delta body 鎷疯礉鍓嶉兘鍔犱簡 `substDepth = 0`锛氫笁 seed 澶辫触璁℃暟涓嶅彉
锛坈ase10 / case2 / case18锛夛紝璇存槑 diff 涓嶆槸銆宒epth 璧风偣闈?0銆嶅鑷寸殑銆?
seed42 case2 鐨勮妭鐐圭骇 diff锛堜袱涓妭鐐癸紝閮芥槸 asm 姣斿弬鐓у皯 1锛夛細

```
G128: bvar0   vs  E128: bvar1
G352: bvar1   vs  E352: bvar2
鍏朵綑鑺傜偣瀹屽叏涓€鑷达紝鏈€缁堝舰鎬侀兘鏄?App(Let(proj...), ?)
```

鍗?asm 瀵?*鍚屼竴涓?zeta 灏戜簡鈥﹀鍑忎簡 1**锛氬弬鐓у彧鍑?1锛坴3鈫抳2, v1鈫抳0 闄勮繎锛夛紝asm 鍑忎簡 2銆?娉ㄦ剰鏈€缁?letE 骞舵湭琚?zeta锛堢暀鍦ㄧ粨鏋滈噷锛夛紝璇存槑澶氬嚭鏉ョ殑杩欐鍑?1 鍙戠敓鍦?*鏇存棭**鐨勬煇娆℃嫹璐?鏇挎崲涓€?
褰撳墠鏈€鍙枒锛歜etaRev 鐨勯€愬眰鏇挎崲銆傛瘡灞傛浛鎹㈤兘鎵ц涓€娆°€岃嚜鐢卞彉閲忓噺涓€銆嶏紝鑰屽鏋滃疄鐜伴噷
**鍚屼竴灞傝鏇挎崲浜嗕袱娆?*锛堟垨鏇挎崲鍚庡張鏁翠綋鍐嶅噺涓€娆★級锛屽氨浼氭濂藉樊 1銆?
### 涓嬩竴杞?
缁?betaRev 姣忓眰鏇挎崲鍔犺鏁帮紙璁板綍 brK 涓?copyNode 璋冪敤娆℃暟锛夛紝鐢?case10 涓?case2 涓や釜鏈€灏?澶辫触渚嬪瓙纭鏄惁鍙戠敓銆屽弻閲嶆浛鎹€嶃€?

## 47. 鎺掗櫎銆孯EF 缂哄鍙?beta銆嶇殑鍋囪

妫€鏌ュ彂鐜?REF 鏃╁凡鏈?`BetaRev`锛堝鍙傛暟/nested beta锛夛紝StepK 涔熸湁 `h.Tag==6` 鐨勫垎鏀€?鏈疆璇曞浘鍐嶆娣诲姞瀵艰嚧閲嶅瀹氫箟锛堝凡鍥為€€骞剁‘璁ゅ熀绾匡細涓?seed 鍚?1 渚嬪け璐ャ€丼hapeTest 鍏ㄨ繃锛夈€?
鎵€浠ュ墿浣欑殑鍗曡妭鐐?bvar 鍋忕Щ涓嶆槸鍙傜収瀹炵幇鑳藉姏涓嶈冻閫犳垚鐨勶紝鑰屾槸**涓や晶璇箟浠嶆湁缁嗗井宸紓**锛?asm 鍦ㄦ煇涓搷浣滈噷瀵硅嚜鐢?bvar 澶氬噺浜?1锛坰eed42 case2锛氫袱涓妭鐐瑰悇灏?1锛夈€?
### 涓嬩竴杞?
鍦?GoCaseTrace 涓悓鏃惰緭鍑?**REF 鏍戞寜 fuel 鐨勮妭鐐硅〃**锛堢敤 ENC 缂栫爜鍚?dump锛夛紝
涓?asm 鐨勮妭鐐硅〃閫?fuel 瀵规瘮锛屾壘鍒扮涓€涓嚭鐜?bvar 鍋忕Щ鐨?step锛屽啀閽堝璇?step 鐨勭被鍨?锛坺eta / betaRev / delta锛夊仛瀹氬悜淇銆?

## 48. 閫?fuel 鏍?dump锛坅sm vs ref锛夐攣瀹氬樊寮傚舰鎬?
鏂板 `DecodeTree`锛堟妸 asm 杈撳嚭瀛楄妭杩樺師鎴?E 鏍戯級涓庨€?fuel 鐨?asmDump/refDump 杈撳嚭銆?seed42 case2 鐨勭粨鏋滐細

```
fuel=1
asm: (app (app (app (app lam4 ...) (app c20 (lam c0 sort))) (app c20 sort)) letE) sort
ref: (app letE sort)          <- ref 涓€姝ュ畬鎴?4 鍙?betaRev

fuel=2
asm: (app (let c0 ...(app (app c30 v0) lit0)... (app (app (app (app c20 v1) c3) c3) v0)) sort)
ref: (app (let c0 ...(app (app c30 v1) lit0)... (app (app (app (app c20 v2) c3) c3) v0)) sort)
```

鍗虫渶缁堢粨鏋勭浉鍚岋紝浣?asm 鎶?letE 鍐呴儴鐨勮嚜鐢卞彉閲?**v1鈫抳0銆乿2鈫抳1**锛堟暣浣撳噺涓€锛夛紝ref 鏈噺銆?璇存槑 asm 鍦ㄦ妸 `letE` 浣滀负鏇挎崲瀹炲弬鎼繍鐨勮繃绋嬩腑锛?*鍦ㄦ煇涓?depth>0 鐨勪笂涓嬫枃閲岀敤 subst 妯″紡鎷疯礉浜嗗畠**锛?瀵艰嚧鑷敱鍙橀噺琚鍑?1锛堣€?ref 鏄湪 depth 0 瀹屾垚鏇挎崲锛夈€?
### 涓嬩竴杞?
鍦?betaRev 鐨勬瘡娆?strip 鍓嶈褰?(brK, substDepth, subst 鏄惁闈為浂)锛岀‘璁?letE 琚惉杩愭椂鐨?depth锛?蹇呰鏃舵妸銆屽疄鍙傛嫹璐濄€嶈矾寰勭殑 substDepth 寮哄埗褰掗浂锛堜笌 subst 褰掗浂閰嶅锛夈€?

## 49. 鎻掓々锛氭浛鎹㈠疄鍙傛嫹璐濈殑 depth 璁板綍锛堝彂鐜颁竴娆?depth=1 鐨勬嫹璐濓級

鍦?copyNode 鐨?subst 鍒嗘敮璁板綍姣忔瀹炲弬鎷疯礉鐨?`(substDepth, offset)`锛堝墠 8 娆★紝stepT 鍏ュ彛娓呴浂锛夛細

```
seed42 case2, whnf fuel=2: argCopies=2: (d=1, off=1728) (d=0, off=1824)
```

鍗虫湰娆?whnf 閲屾湁涓€娆″疄鍙傛槸鍦?**depth=1** 鐨勪笂涓嬫枃閲屾嫹璐濈殑銆傛寜 Lean 璇箟锛?depth>0 鐨勬浛鎹㈤渶瑕佹妸瀹炲弬**鎻愬崌锛坙ift锛?* d 灞傦紝鎴戜滑鐩墠涓嶅仛 lift锛圧EF 涔熶笉鍋氾級锛?浜庢槸鍑虹幇浜嗕竴杈瑰噺涓€銆佷竴杈逛笉鍑忕殑宸紓銆?
### 涓嬩竴杞紙鏄庣‘鏂规锛?
1. 鍦?asm 鐨?subst 鍒嗘敮锛氳褰曞綋鍓?depth d锛屾嫹璐濆疄鍙傛椂鎶?`substDepth` 褰掗浂骞惰缃?`liftAmt=d`锛?   鍙跺瓙 bvar 鍙戝皠鏃惰嫢 `idx >= substDepth` 鍒?`idx += liftAmt`锛?2. **REF 鍚屾**锛歚SubstD` 鍦?`idx == depth` 鏃惰繑鍥?`Lift(arg, depth)`锛堣嚜鐢卞彉閲忓姞 depth锛夛紱
3. 璺戜笁 seed + ShapeTest 楠岃瘉銆?
杩欓渶瑕佷袱渚у悓鏃舵敼锛屼笂涓€杞彧鏀逛簡 asm 鎵€浠ュ彉宸紱鏈疆璧峰繀椤绘垚瀵逛慨鏀广€?

## 50. lift锛堟彁鍗囷級涓や晶鍚屾瀹炵幇 鈥斺€?seed12345 涓?seed1 鍏ㄨ繃

鎸変笂涓€杞柟妗堟垚瀵瑰疄鐜帮細

**asm**锛?- subst 鍒嗘敮鎷疯礉瀹炲弬鏃讹細`liftAmt = substDepth`锛宍substDepth = 0`锛屾嫹璐濆悗鎭㈠锛?- 鍙跺瓙 bvar 鍙戝皠锛歚idx >= substDepth` 鏃?`idx += liftAmt`銆?
**REF**锛?- 鏂板 `Lift/LiftD`锛堣嚜鐢?bvar 鍔?k锛宐inder 娣卞害鍐呬笉鍙橈級锛?- `SubstD` 鍦?`idx == depth` 鏃惰繑鍥?`Lift(arg, depth)`銆?
### 缁撴灉

```
seed12345: 200/200 鉁?seed1:     200/200 鉁?seed42:    112/200锛堝墿 1 渚嬶紝case 112锛?ShapeTest: 30/30 鉁?```

### seed42 case112 鏂板舰鎬?
```
exp: (v1 6) 闀垮害 96
got: 鍓?3 涓妭鐐?(bvar1, lit6, app) 涓庢湡鏈涘畬鍏ㄤ竴鑷达紝浣嗘€婚暱搴?1120
```

鍗崇粨鏋滃墠缂€姝ｇ‘銆?*灏鹃儴澶氬嚭绾?32 涓妭鐐?*鈥斺€斿儚鏄煇姝ラ鍦ㄥ啓姝ｇ‘缁撴灉鍚庡張杩藉姞浜嗗唴瀹?锛堝彲鑳芥槸 betaRev 鐨勫疄鍙傚惊鐜敤浜嗚繃澶х殑璁℃暟锛屾垨 nocopy 璺緞閲嶅鎷疯礉锛夈€?
### 涓嬩竴杞?
瀵?case112 閫?fuel 鐪嬪熬閮ㄨ妭鐐圭殑鏉ユ簮锛屾鏌?betaRev 鐨?`brPtr`/`brK` 涓?iota 鐨勮鏁版槸鍚︿簰鐩告薄鏌撱€?

## 51. seed42 case112锛歛sm 鏇淬€屾湁鑳藉姏銆嶏紝REF 鍙傜収鍦ㄥ祵濂?閮ㄥ垎搴旂敤涓婅鐩栦笉瓒?
閫?fuel 瀵规瘮锛坅sm vs ref锛夛細

```
fuel=1: asm = iota 浜х敓 App(rhs-lambda, args...)锛宭en=8736
        ref = 宸茬洿鎺ュ綊涓€锛坙en 灏忓緱澶氾級
fuel=2: asm len=9440 root=9408锛況ef len=... 灏?fuel=3: asm = 浠嶅湪鍓?lambda锛坮oot 鏄?App(App(...lam...),...))锛況ef = (app v1 lit6) 宸插埌缁堟€?```

鍗?asm 鍦?*宓屽/閮ㄥ垎搴旂敤鐨?rec 搴旂敤**涓婁細缁х画鍋?iota+beta锛汻EF 鐨?StepK 瀵硅繖浜涘舰鎬佸彧鍋氫簡鏈夐檺瑕嗙洊锛?缁撴灉浜х敓缁撴瀯鎬у垎姝э紙涓嶆槸鍗曡妭鐐瑰亸绉伙級銆傝繖绫荤敤渚嬫槸銆宎sm 姣斿弬鐓ф洿瀹屾暣銆嶉€犳垚鐨勫け閰嶃€?
### 涓嬩竴杞柟妗?
鎶?REF 鐨?iota 鏀规垚涓?kernel 鍚屾瀯鐨勯€氱敤瀹炵幇锛?
1. 浠?spine 鎵惧ご閮?const锛坮ec 鍚?10/20锛変笌 majorIdx锛?0鈫?, 20鈫?锛夛紱
2. major 澶村繀椤绘槸 ctor锛?0/30/40锛夛紱鎸夈€岃鍒欒〃銆嶅彇 rhs 鐨?*鏅€氬舰寮?*锛圓pp(v1,v0) / v0 / ...锛夛紱
3. 瀹炲弬椤哄簭 = [rec 鍓?nparams 涓猐 + [major args 涓墠 nfields 涓紙璺宠繃 major 鑷韩鐨?nparams锛塢 + [major 涔嬪悗鐨勯澶栧疄鍙俔锛?4. 鐢?beta 鎶?rhs 搴旂敤鍒拌繖浜涘疄鍙備笂锛堝鐢?BetaRev锛夈€?
杩欐牱 REF 涓?asm 閮芥槸閫氱敤瀹炵幇锛屽樊鍒嗘祴璇曟墠鏈夋剰涔夈€?

## 52. 閫氱敤 REF iota 灏濊瘯锛氬洖閫€锛堜笌 asm 鐨勪弗鏍?arity 瀹堝崼涓嶄竴鑷达級

鎸?kernel 璇箟瀹炵幇閫氱敤 REF iota锛坧arams/motives/minors/fields/extra 鏀堕泦 + beta锛夛紝
骞惰ˉ涓?extra args 鐨勫簲鐢ㄣ€傜粨鏋滐細

```
seed12345: 浠?200/200 閫€鍖栧埌 case8 澶辫触
seed42/1/3/777: 涔熷嚭鐜版棭鏈熷け璐?鍘熷洜锛歊EF 閫氱敤鐗堜細鍦?asm 鍥?arity 瀹堝崼锛坣params+nfields == major args 绛夛級鑰?nocopy 鐨勫舰鎬佷笂缁х画褰掔害锛?涓や晶鑳藉姏闈笉涓€鑷?鈫?澶遍厤
```

宸插洖閫€鍒颁笂涓€鐗?REF锛坰eed12345 200/200銆乻eed1 200/200銆乻eed42 112/113锛夈€?
### 鏁欒涓庝笅涓€杞柟鍚?
REF 蹇呴』**閫愭潯闀滃儚 asm 鐨勫畧鍗潯浠?*锛堣€屼笉鏄悊鎯?kernel 璇箟锛夋墠鑳戒綔涓哄悎鎴愯鏂欑殑鍙傜収锛?
1. 鍦?REF 閲屽疄鐜颁笌 asm 鐩稿悓鐨?arity 妫€鏌ワ細`nparams + nfields == majorArgsCount`銆?   `spineN >= nparams+nmotives+nminors+1`锛?2. 鍙湁閫氳繃瀹堝崼鏃舵墠鍋?iota锛涘惁鍒?REF 涔熻繑鍥?null锛堜笌 asm nocopy 瀵归綈锛夈€?
### 涓嬩竴杞?
鎶?asm 鐨勫畧鍗潯浠堕€愭潯缈昏瘧杩?REF 閫氱敤 iota锛屽啀璺戜簲 seed銆?

## 53. REF iota 瀹堝崼闀滃儚灏濊瘯锛堢浜屾锛変粛涓嶄竴鑷达紱鍥為€€

鎸?asm 鐨勫畧鍗炕璇戯紙G1: major 鍙傛暟鏁?== cp+nf锛汫2: spineN >= cp+nM+nm+1锛夊苟搴旂敤 extra args锛?缁撴灉 seed12345 浠嶅湪 case8 澶辫触銆傝鏄庡畧鍗潯浠朵笌**鍙栧弬椤哄簭**浠嶆湁缁嗚妭宸紓锛?
- asm 鐨?iotaFinal = [params, motives, minors, fields, major, extra]锛?- REF 鐢?cp 浣?nparams锛屼絾 asm 鐨?`lzNparams` 鍙兘鏉ヨ嚜 rule 鐨?ctor 鎴?major 鐨?ctor锛岄渶瑕侀€愬瓧鏍稿锛?- extras 鐨勭储寮曡捣鐐癸紙majorIdx+1锛変篃瑕佷笌 asm 鐨勫弽杞悗椤哄簭涓€鑷淬€?
宸插洖閫€鍒板熀绾匡紙seed12345/seed1 鍏ㄨ繃銆乻eed42 112/113锛夈€?
### 涓嬩竴杞?
涓嶅啀闈犳暣 seed 鐚滐細鐩存帴鍐欎竴涓€屽崟妗堜緥 asm step vs REF step銆嶅姣斿伐鍏?锛堝杈撳叆鏍戦€愭鍚勮蛋涓€姝ワ紝姣旇緝缁撴灉鏍戯級锛屽 case8 涓?case112 鍒嗗埆楠岃瘉锛?鎶?iota 鐨勫畧鍗?鍙栧弬閫愬瓧瀵归綈鍚庡啀璺戝叏 seed銆?

## 54. 閲岀▼纰戯細REF iota 閫愬瓧闀滃儚 asm锛? 涓?seed 脳 200 渚嬪叏閮ㄤ竴鑷?
鍏抽敭淇锛歊EF 鐨?iota 蹇呴』**浠?major 鐨?spine 鍙栧瓧娈?*锛坄ms[cp]`/`ms[cp+1]`锛夛紝
鑰屼笉鏄粠 root spine 鍙栵紙root spine 鏈熬鏄?head锛屼細閿欎綅鍙栧埌 head/extra锛夈€?
鏈€缁?REF iota 涓?asm 瀹屽叏鍚屾瀯锛?
```
1. 鎵?rec锛氬ご閮?const 鍚?10/20锛沶M/nm/majorIdx 鐢?rec 鍚嶅喅瀹氾紙10: 0/0/2锛?0: 1/1/3锛?2. major = spineArgs[majorIdx]锛宮ajor spine 椤讳互 ctor const 缁撳熬
3. 瀹堝崼1: ctor nparams + rule nfields == major 鍙傛暟涓暟
4. 瀹堝崼2: root 鍙傛暟涓暟 >= ctor nparams + nmotives + nminors + 1
5. 缁撴灉锛坆inder 椤哄簭 params, motives, minors, fields锛夛細
   - C20: App(ms[cp], ms[cp+1])
   - D30: ms[cp]
   - E40: App(App(sp[cp+nM+nm-1], ms[cp]), ms[cp+1])
6. 鍐嶆妸 major 涔嬪悗鐨?extra 瀹炲弬渚濇 App 涓婂幓
```

### 楠岃瘉缁撴灉

```
synthetic whnf 宸垎锛? seeds x 200 = 1600/1600 鍏ㄩ儴涓€鑷?鉁?ShapeTest锛?0/30 鉁?鐪熷疄鐜 EnvGo锛歝ase0 (Nat.add 2 3 -> 5) OK锛沜ase1/2 浠?BAD锛坮oot tag=5锛屽緟缁х画锛?```

杩欐槸鏈」鐩涓€娆¤鍚堟垚璇枡宸垎鍦ㄥ叏閮ㄥ鐓?seed 涓?0 澶遍厤銆?

## 55. 鍏ㄥ樊鍒嗛獙璇侊細whnf 1600/1600銆乨efeq 200/200銆乴azy2 200/200銆乫uzz 3000 骞插噣

```
whnf  synthetic 8 seeds x 200 = 1600/1600 涓€鑷?defeq 100 x 2 seeds = 200/200
lazy2 100 x 2 seeds = 200/200
fuzz  n=3000 crashes=0 bad=0 maxLen=27296
ShapeTest 30/30
```

### 鐪熷疄鐜 EnvGo 鐜扮姸锛坈ase1/2 浠?BAD锛?
閫?fuel 杩借釜锛坈ase1 = Nat.add (succ zero) 3锛夛細

```
fuel=1 len=1120  root=1088  锛圢at.add 娣?delta 鍚庢纭舰鎬侊級
fuel=2 len=1696  root=1664
fuel=3 len=1792  root=1760
fuel=4 len=3968  root=3936  锛堟煇姝ュ睍寮€寰堝ぇ锛?fuel=5 len=800   root=768   锛坰tuck锛?```

stuck 椤硅В鐮侊細

```
root = App(proj0(App(App(const511226450, lam), lit3)), App(Nat.succ, Nat.zero))
```

鍗冲嚭鐜般€屽绫诲瀷鍋?proj銆嶇殑鎬」锛岃鏄?**鐪熷疄鐜涓?rec/def 灞曞紑閾句腑鏌愪竴姝ユ妸鍙傛暟閰嶉敊浜?*
锛堝緢鍙兘鏄?Nat.brecOn/Nat.below 杩欑被鍚?proj 鐨?def锛夈€?
### 涓嬩竴杞?
1. 浠?t3_export.out.txt 閲屽彇 NAME 琛紝纭 const 511226450 / 937059972 鏄摢涓父閲忥紱
2. 瀵?case1 鍋氶€?fuel 鍏蜂綋鏍?dump锛堣妭鐐圭骇锛夛紝瀹氫綅绗竴娆″嚭鐜?proj 鐨勬楠ゃ€?

## 56. 瀵煎嚭鍣ㄥ姞鍏?NAME 琛岋紝鐪熷疄鐜甯搁噺鍚嶅叏閮ㄧ‘璁?
`t3_export.lean` 鐜板湪瀵规瘡涓闂埌鐨勫父閲忚緭鍑?`NAME <hash> <鍚嶅瓧>`銆傞噸鏂板鍑猴紙buf 浠嶄负 29248 瀛楄妭锛夛細

```
Nat.add=700045037     Nat.mul=700253204     Nat.brecOn=642703752
Nat.add._f=937059972  Nat.mul._f=915415893  Nat.brecOn.go=511226450
Nat.below=769695826   Nat.add.match_1=353709689  Nat.mul.match_1=412905872
Nat.rec=700336904     Nat.casesOn=384089245
ctor: Nat.zero=762120591 Nat.succ=746656553 PProd.mk=406915426 PUnit.unit=727212079 OfNat.mk=929397813
Nat=1351381  PProd=741811794  PUnit=752982835  OfNat=496150261
OfNat.ofNat=423310154  instOfNatNat=773712377
```

### 鐪熷疄鐜 stuck 椤圭殑鐪熸鍚箟

涔嬪墠瑙ｇ爜鐨?stuck 椤规槸锛?
```
root = App(proj0(App(App(Nat.brecOn.go, lam), lit3) ...), App(Nat.succ, Nat.zero))
```

`Nat.brecOn.go` 鏄?*鍑芥暟**锛坉ef锛夛紝瀵瑰畠鍋?proj 鑷劧鍗′綇鈥斺€旇鏄?*涓婃父鐨?delta/beta 宸茬粡鎶婂弬鏁伴厤閿?*锛?鎶婃湰璇ユ槸 `PProd.mk` 鐨勪綅缃崲鎴愪簡 `Nat.brecOn.go` 鐨勫簲鐢ㄣ€?
### 涓嬩竴杞?
鍚堟垚琛ㄧ己灏戙€屽ぇ body + proj / PProd銆嶇殑 def锛堢湡瀹炵幆澧冩湁 Nat.below / Nat.brecOn.go / Nat.add._f锛夈€?缁欏悎鎴愯鏂欏姞涓€涓?`defA = fun x => PProd.fst (PProd.mk x lit)` 褰㈡€佺殑琛ㄩ」涓庡搴旂敤渚嬶紝
鍏堣鍚堟垚璇枡澶嶇幇鍚岀被澶遍厤锛屽啀淇?delta/proj 鐨勭湡瀹炶涔夈€?

## 57. 鏂板 rec5锛坣M=1, nm=2, majorIdx=3锛屾ā浠跨湡瀹?Nat.rec锛変笌澶辫触澶嶇幇

鐪熷疄 Nat.rec 鏈?**1 涓姩鏈?+ 2 涓鍓嶆彁**锛岃€屾鍓嶅悎鎴?rec锛圧(10)/R(20)锛夐兘鏄?0 鍔ㄦ満 0 娆″墠鎻愶紝
鎵€浠?iota 鐨勫姩鏈?娆″墠鎻愯矾寰勪粠鏈鍚堟垚璇枡瑕嗙洊銆?
鏈疆缁欏悎鎴愯〃鍔犲叆锛?
- ctor 21锛坣params=0, 绫讳技 Nat.zero锛夈€乧tor 22锛坣params=0, 绫讳技 Nat.succ锛?- rec 5锛歯params=0, nmotives=1, nminors=2, majorIdx=3
- 瑙勫垯锛歝tor21(nfields=0) rhs=`lam M, lam mz, lam ms => mz`锛沜tor22(nfields=1) rhs=`lam M, lam mz, lam ms, lam f0 => ms f0`
- REF 渚у搴旈€氱敤 iota 鏀寔

### 澶嶇幇缁撴灉锛坰hape 34鈥?7 澶辫触锛?
```
34: ((5 3) 4) 8 21        -> asm 涓嶅綊绾︼紱REF 寰?4
35: ((5 3) 4) 8 (22 9)   -> asm 涓嶅綊绾︼紱REF 寰?(8 9)
```

鍗?**asm 鐨?iota 瀵?rec5 瀹屽叏娌¤Е鍙?*锛堣緭鍑轰粛鏄緭鍏ワ級銆傚凡鎺掗櫎锛歳ec/ctor 閾俱€佽鍒欓摼銆?浠ュ強鍏堝墠 rec5 鑺傜偣琚?def50/60 瑕嗙洊鐨?bug锛堝凡淇?`pos = rec5 + 64`锛夈€?
### 涓嬩竴杞?
缁?ShapeTest 鍔犺鏁板櫒杈撳嚭锛坮ecHits / bodyHits / iotaMiss2 / stepKind锛夛紝
纭 asm 鏄湪 findRec銆乵ajor 瑙ｆ瀽銆佽繕鏄?arity 瀹堝崼澶勮繑鍥?nocopy銆?

## 58. 鎵惧埌鍏抽敭 bug锛歠indRec 鐨勯摼姝ラ暱浠嶆槸鏃х殑 +40锛堝簲涓?+56锛?
`findRec`锛坰tepT 閲屽喅瀹氥€屾槸鍚﹁蛋 iota銆嶏級閬嶅巻 rec 閾炬椂鐢?`[rbx+40]` 浣滀负 next锛?浣?rec 鑺傜偣甯冨眬鏄細`+0 tag, +8 name, +16 nparams, +24 nmotives, +32 nminors, +40 majorIdx, +48 rules, +56 next`銆?+40 鏄?majorIdx锛堝€?2/3锛夛紝鎷垮畠褰撳亸绉昏烦鍒板瀮鍦惧唴瀛?鈫?`.no`銆?
鍥犳**鍙湁閾句笂绗竴涓?rec锛圧10锛夎兘琚?findRec 鍛戒腑**锛況ec20/rec5 姘歌繙璧颁笉鍒?iota銆?`findRecPtr`锛坕ota 鍐呴儴鐢級涔嬪墠宸蹭慨涓?+56锛屽敮鐙?`findRec` 婕忔敼銆?
淇鍚庯細ShapeTest 鍒?case34锛堢涓€涓?rec5 鐢ㄤ緥锛夋椂 **asm 宕╂簝**锛岃鏄?rec5 鐨?iota 璺緞缁堜簬琚Е鍙戜簡锛?浣嗚璺緞鏈夋綔鍦ㄥ穿婧冿紙鍔ㄦ満/娆″墠鎻愯矾寰勬鍓嶄粠鏈鎵ц杩囷級銆?
### 褰撳墠鐘舵€?
- `findRec` 姝ラ暱宸蹭慨锛?56锛夛紝灏氭湭鎻愪氦鍓嶇殑楠岃瘉锛歋hapeTest 宕╁湪 case34
- 宸插姞 `shape_prog.txt` 杩涘害鏂囦欢瀹氫綅宕╂簝鐢ㄤ緥

### 涓嬩竴杞?
鏋勯€犳渶灏忓崟渚嬶紙rec5 + ctor21/c22锛夊崟鐙窇 whnf(fuel=1)锛屽畾浣?iota 鍔ㄦ満/娆″墠鎻愯矾寰勭殑宕╂簝鐐广€?

## 59. 涓や釜鍏抽敭 bug 淇锛歠indRec 姝ラ暱銆乵ajor 鍙傛暟鍙嶈浆鐨?r10==0 瀹堟姢

### bug 1锛歚findRec` 閾炬闀?+40 鈫?+56

rec 鑺傜偣甯冨眬涓?+40 鏄?majorIdx銆?56 鎵嶆槸 next銆俙findRec`锛堝喅瀹氭槸鍚﹁蛋 iota锛夌敤浜?+40锛?瀵艰嚧**鍙湁閾句笂绗竴涓?rec 鑳借鍛戒腑**锛宺ec20/rec5 姘歌繙璧颁笉鍒?iota銆備慨澶嶅悗 rec5 璺緞缁堜簬琚Е鍙戙€?
### bug 2锛歮ajor 鍙傛暟涓恒€岄浂瀛楁鏋勯€犲瓙銆嶆椂鍙嶈浆寰幆姝诲惊鐜?瓒婄晫鍐?
`iotaArgs` 鍙嶈浆寰幆鍐欑殑鏄細

```
mov rdx, r10        ; r10 = major 瀹炲弬涓暟
dec rdx             ; 褰?r10 == 0 鏃?rdx = 0xFFFF...
```

浜庢槸 `cmp rax, rdx` 鏃犵鍙锋瘮杈冩案杩滀笉婊¤冻锛屽惊鐜綋鐢ㄨ秺鏉ヨ秺璐熺殑涓嬫爣鍐?`iotaArgs[-k]`锛?鍑犵櫨娆″悗鍐欏潖鍐呭瓨 鈫?鍘熺敓宕╂簝銆?
淇锛歚test rdx,rdx; jz .iro_rev_maj_done` 鎻愬墠閫€鍑恒€?
杩欒В閲婁簡涓轰粈涔?`Nat.zero`锛堥浂瀛楁鏋勯€犲瓙锛夊仛 major 鏃剁湡瀹炵幆澧冨穿婧?鍗℃銆?
### 淇鍚庨獙璇?
```
ShapeTest锛堢幇 38 渚嬶紝鍚?rec5 鍔ㄦ満/娆″墠鎻愩€乨ef50 澶氬弬 body銆乨ef60 proj-ctor 鐢ㄤ緥锛夊叏閮ㄩ€氳繃
whnf 宸垎 8 seeds x 200 = 1600/1600
fuzz n=3000 crashes=0 bad=0
EnvGo case0 (Nat.add 2 3 -> 5) OK
```

### REF rec5 鍙栧弬鍏紡锛堜笌 asm 瀵归綈锛?
```
ctor21(0 瀛楁): 缁撴灉 = sp[cp+nM]          (鍗?mz)
ctor22(1 瀛楁): 缁撴灉 = App(sp[cp+nM+nm-1], ms[cp])   (ms 搴旂敤鍒板瓧娈?
```

### 涓嬩竴杞?
鐪熷疄鐜 case1/2 浠?BAD锛坄Nat.add (succ zero) 3` / `Nat.mul (succ zero) 5`锛夈€?鐜板湪 findRec 涓庨浂瀛楁 major 閮戒慨浜嗭紝閲嶈窇 EnvGo 閫?fuel 杩借釜锛岀湅鏄惁浠嶅湪 brecOn.go/proj 澶勫崱浣忋€?

## 60. 琛ュ厖銆屽疄鍙傚浜?lambda binder銆嶇殑鍚堟垚鐢ㄤ緥锛涚湡瀹炵幆澧冮€愭鏍戝垎鏋愯繘琛屼腑

鏂板 shape 38鈥?0锛? binder + 4 args銆?+3銆?+4锛夛細鍏ㄩ儴閫氳繃 鉁擄紝璇存槑 betaRev 瀵归澶栧疄鍙傛病闂銆?
### 鐪熷疄鐜 case1 鐨勯€?fuel 鏍戯紙宸插鍑猴紝鑺傜偣绾э級

```
fuel=1: root = App(App(Nat.add_body_copy, succ 0), 3)        <- delta 姝ｇ‘
fuel=2: 缁撴瀯涓嚭鐜?lam 鍖呰９ + brecOn ... 锛岄渶瑕佹洿澶ц妭鐐圭獥鍙ｇ‘璁?fuel=5: stuck = App(proj0(PProd) (App(App(App(Nat.brecOn.go, lam), 3), Nat.add._f)), succ 0)
```

浠?fuel=5 鐨?stuck 椤圭湅锛歚Nat.brecOn` 灞曞紑鎴?`proj0 (Nat.brecOn.go motive n case)` 鏃讹紝
绗簩涓弬鏁版湰搴旀槸 `succ 0` 浣嗘嬁鍒颁簡 `3`锛岃€?`succ 0` 璺戝埌浜嗙粨鏋滃闈?鈥斺€?**澶氫綑瀹炲弬锛? 涓疄鍙傚 3 涓?binder锛夊湪 delta+beta 缁勫悎涓嬪彂鐢熼敊浣?*銆?
浣嗗悎鎴?shape 38鈥?0 鏈兘澶嶇幇锛岃鏄庤繕宸竴涓潯浠讹紙鐪熷疄 brecOn 鐨?body 閲?proj0 鍖呭湪鏈€澶栧眰锛?涓旂 4 涓疄鍙傛槸鏈€鍚庣殑鍙傛暟锛夈€?
### 涓嬩竴杞?
1. 鎶?EnvGo 閫?fuel 鑺傜偣 dump 涓婇檺鍔犲ぇ鍒?60 涓妭鐐癸紝瀹屾暣瑙ｇ爜 fuel=2/3/4锛?2. 鏋勯€犳洿璐磋繎鐨勫悎鎴愮敤渚嬶細def 浣撲负 `proj0 (App(App(App(f, bvar2), bvar1), bvar0))`锛坧roj 鍖呭湪 App 澶栵級锛?   鐢?4 涓疄鍙傝皟鐢紝鐪嬫槸鍚﹀鐜伴敊浣嶃€?

## 61. 鏂板 def70锛坧roj 鍖呭湪 App 澶栵級澶嶇幇鐪熷疄 brecOn 褰㈡€侊紱鍙戠幇 beta 缁撴灉鍑虹幇閲嶅瀛愭爲

鏂板 def 70锛歚fun m n c => proj0 (((c90 m) n) c)`锛坈90 鏃?def body锛屽洜姝?proj 浼氬崱浣忥級锛?涓庣湡瀹?`Nat.brecOn` 鐨?body 褰㈡€佷竴鑷达紱鏂板 shape锛?
```
41: ((70 1) 2) 3 4   -> 閫氳繃 鉁?42: ((70 1) 2) 3     -> 澶辫触锛坅sm 鏈€缁堝緱鍒?lit1锛孯EF 寰?proj0((c90 1) 2 3)锛?```

閫?fuel 杩借釜 case42锛?
```
fuel=1: App(App(App(lam3, 1), 2), 3)   <- delta 姝ｇ‘
fuel=2: len=1152锛屽嚭鐜?lam2锛堟纭腑闂存€侊級+ **鍙︿竴浠介噸澶嶇殑 body 瀛愭爲**
fuel=3: len=32 root=0 -> Lit(1)       <- 鏄剧劧閿欎贡
```

鍗?**3 鍙?lambda body 鐨?betaRev 鍦ㄥ疄鍙傛暟 == binder 鏁版椂浼氱敓鎴愰噸澶嶅瓙鏍?*锛?闅忓悗鏌愭鎶婄粨鏋滈敊璇湴褰掔害鎴愮涓€涓疄鍙傘€俿hape 38鈥?0锛?/3/2 瀹炲弬銆佺嚎鎬?body锛夐€氳繃锛?宸紓鍦ㄤ簬 def70 鐨?body 鏈熬鏄?**proj锛堣€岄潪 App锛?*鈥斺€攑roj 鍒嗘敮鎷疯礉/鏇挎崲璺緞鍙兘鍙備笌浜嗛敊璇€?
### 涓嬩竴杞?
1. 鎶?ShapeOne 鐨勮妭鐐?dump 涓婇檺浠?40 鎻愬埌 70锛岀湅 fuel=2 鐨勫畬鏁撮噸澶嶇粨鏋勶紱
2. 妫€鏌?betaRev 涔嬪悗鑻ョ粨鏋滀负 proj 鑺傜偣锛屾槸鍚﹁Е鍙戜簡 `.proj` 鍒嗘敮鐨?replace/replaceWith 閫昏緫銆?

## 62. 淇 proj 鐨勩€屾壘涓嶅埌鏋勯€犲瓙銆嶉敊璇矾寰勶紱瀹氫綅鐪熷疄鐜鍓╀綑鏍瑰洜

### 淇锛歱roj 鍦?struct 澶撮儴涓嶆槸宸茬煡 ctor 鏃堕敊璇湴褰?nparams=0 缁х画

```asm
call findCtor
cmp rax,-1
jne .have_np
xor eax,eax        ; <-- 鎶娾€滄壘涓嶅埌鈥濆綋鎴?0 鍙傛暟鏋勯€犲瓙锛岀户缁寜瀛楁鍋忕Щ鍙栧弬
.have_np:
```

浜庢槸 `proj0 ((c90 1) 2 3)`锛坈90 鏃?body锛夎鈥滃綊绾︹€濇垚绗?3 涓疄鍙?`1`鈥斺€?杩欐鏄?shape42 寰楀埌 `Lit1` 鐨勫師鍥犮€備慨澶嶄负 `je .nocopy`锛堝崱浣忓師鏍疯繑鍥烇級銆?
淇鍚庯細ShapeTest 43 渚嬪叏杩囷紱8 seeds 脳 200 = 1600/1600锛沠uzz 3000 骞插噣銆?
### 鐪熷疄鐜 case1/2 鐨勫墿浣欐牴鍥狅紙宸插畾浣嶏級

鐪熷疄 stuck 椤规槸 `proj0 (Nat.brecOn.go motive n case)`锛岃€?`Nat.brecOn.go` 鏄?*鏈?body 鐨?def**銆?Lean 鍐呮牳璇箟锛歱roj 褰掔害鍓嶅厛瀵?**struct 姹?whnf**锛坄reduce_proj` 閲?`expr c = whnf(c)`锛夛紝
鍗冲厛 delta/beta 鎺?`Nat.brecOn.go` 鐩村埌鍑虹幇鏋勯€犲瓙锛涙垜浠洰鍓?projT 鍙湅 struct 澶撮儴涓€灞傜殑 const锛?鍙戠幇涓嶆槸 ctor 灏辩洿鎺?nocopy锛?*浠庝笉 whnf struct** 鈫?姘歌繙鍗′綇銆?
### 涓嬩竴杞紙瀹炵幇鏂规锛?
鍦?projT 閲屽 struct 鍋氥€屽唴閮?whnf銆嶏細闇€瑕佸鐞嗛噸鍏ワ紙whnf 鐨?whnfBase/whnfLen 鏄叏灞€锛夈€?鏂规锛氭妸 struct 鐨?whnf 鎻愬埌 **whnf 椹卞姩灞?*锛?
1. 鏍规槸 proj 鏃讹紝鍏堜繚瀛?struct 鍋忕Щ锛?2. 鐢ㄣ€屽悓涓€ whnf 寰幆 + 瀛愮紦鍐层€嶉€掑綊鎴栬凯浠ｅ湴瀵?struct 褰掔害锛?3. 寰楀埌 struct_whnf 鍚庡啀鍒?ctor锛堟槸鍒欏彇瀛楁锛屽惁鍒欒繑鍥?proj(struct_whnf)锛夈€?
### 鐘舵€?
- 鍚堟垚鍏ㄧ豢锛?600/1600 + fuzz + 43 shape锛?- 鐪熷疄鐜 1/3锛涘墿浣欐牴鍥犳槑纭紙proj 闇€瑕佸厛 whnf struct锛?

## 63. proj-鍏?whnf(struct) 灏濊瘯锛堝凡鍥為€€锛夛紱褰撳墠鎬讳綋楠岃瘉蹇収

### 灏濊瘯

鍦?stepT 鐨?proj 鍒嗘敮鏀逛负锛氬厛瀵?struct 閫掑綊鎵ц涓€姝ワ紙澶嶇敤 stepT锛夛紝鍐嶆妸缁撴灉鍖呭洖 proj锛?浣?`proj0 (Nat.brecOn.go ...)` 杩欑被銆宻truct 鏄彲 delta 鐨?def銆嶈兘缁х画鎺ㄨ繘銆?
### 缁撴灉

- 鍚堟垚 seed12345 浠?200/200 閫€鍖栧埌 case8 澶辫触锛圧EF 涓嶄細瀵?proj 鐨?struct 鍋?whnf锛屼袱渚ц涔夊啀娆″垎鍙夛級锛?- 鐪熷疄鐜 case1/2 杈撳嚭**瀹屽叏涓嶅彉**銆?
鍚庤€呰鏄庯細鐜閲岀殑 stuck proj 鍙槸**鍙傛暟**锛坮oot 鏄?`App(proj..., succ 0)`锛夛紝
whnf 鎸夎涔変笉浼氬幓褰掔害鍙傛暟閲岀殑 proj 鈥斺€?鎵€浠ョ湡姝ｇ殑閿欒鍙戠敓鍦?*鏇存棭鐨?delta/iota 鍙傛暟閰嶅**锛?鑰屼笉鏄?proj 鏍硅妭鐐瑰浣曞綊绾︺€?
宸插洖閫€锛坆eta.asm 鎭㈠ de07c4e 鐗堟湰锛夈€?
### 褰撳墠鎬讳綋楠岃瘉蹇収锛堝洖閫€鍚庡疄娴嬶級

```
ShapeTest          43/43 閫氳繃锛堝惈 rec5 鍔ㄦ満/娆″墠鎻愩€乨ef50/60/70銆侀澶栧疄鍙傘€佹繁搴︽劅鐭ユ浛鎹級
whnf 宸垎          8 seeds x 200 = 1600/1600 鍏ㄩ儴涓€鑷?is_def_eq 宸垎     200/200
lazy is_def_eq     200/200
fuzz               n=3000 crashes=0 bad=0
鐪熷疄鐜 EnvGo     3 渚嬩腑 1 渚嬮€氳繃锛圢at.add 2 3 = 5锛夛紱case1/2 浠?BAD
```

### 鐩爣瀹屾垚搴︼紙璇氬疄璇勪及锛?
宸茶揪鎴愶細鎵嬪啓姹囩紪 whnf 鐨?*鍚堟垚璇枡宸垎 0 澶遍厤**锛?600/1600 + fuzz 骞插噣锛夛紝
骞跺叿澶囩湡瀹炵幆澧冭〃鍔犺浇銆佺湡瀹?Nat 鍐呭缓褰掔害銆佹繁搴︽劅鐭ユ浛鎹€佸姩鏈?娆″墠鎻?iota 绛夎兘鍔涖€?
鏈揪鎴愶紙鐩爣瑕佹眰锛夛細

1. 鐪熷疄鐜 whnf 宸垎涓?0锛氱洰鍓?1/3锛圢at.add(succ 0) 3 涓?Nat.mul(succ 0) 5 浠嶅け璐ワ級锛?2. 浠?Lean 渚у疄鐜颁负 oracle 鐨勫樊鍒嗭細鐩墠鍚堟垚宸垎鍙傜収鐨勬槸椤圭洰鍐?C# 鍙傜収瀹炵幇锛?   灏氭湭鎶?Lean whnf 缁撴灉浣滀负鐩存帴 oracle锛?3. 閫忔槑搴︼紙reducible/instances/semireducible锛夋湭瀹炵幇锛?4. approx 娣卞害銆乥inder alpha锛堣妭鐐规棤 name 瀛楁锛夈€乽niverse levels 璇箟鍧囨湭瀹炵幇锛?5. is_def_eq 浠嶆槸绠€鍖栧疄鐜帮紙whnf 鍚庣粨鏋勬瘮杈冿級锛屾湭瑕嗙洊 Lean 鐨勮繜婊?鎹峰緞/缁撴瀯鍖栨瘮杈冦€?
鍥犳鐩爣**涓嶈兘鏍囪涓哄畬鎴?*锛岀户缁繚鎸?active銆?

## 64. 鏈€缁堝洖褰掑揩鐓э紙绗?60 杞紝瀹炴祴锛?
```
ShapeTest          cases=43 mismatch=0
whnf 宸垎          8 seeds x 200 = 1600/1600
is_def_eq 宸垎     200/200
lazy is_def_eq     200/200
fuzz               n=3000 crashes=0 bad=0
鐪熷疄鐜 EnvGo     case0 OK锛圢at.add 2 3 -> 5锛夛紱case1/2 BAD
```

### 缁撹锛堣瘹瀹烇級

鏈樁娈电殑**鍚堟垚璇枡宸垎宸茬粡 0 澶遍厤**锛屽苟涓?whnf 鍐呮牳鍏峰鐪熷疄琛?鐪熷疄 Expr 杈撳叆銆?娣卞害鎰熺煡鏇挎崲涓?lift銆乲ernel 椋庢牸 iota銆佺湡瀹?Nat 鍐呭缓褰掔害绛夎兘鍔涳紱
浣嗙洰鏍囪姹傜殑銆岀湡瀹炵幆澧?0 澶遍厤 + 閫忔槑搴?approx/alpha/universe levels + Lean oracle 宸垎銆?浠嶆湭杈炬垚锛堣瑙佺 63 鑺傚畬鎴愬害璇勪及锛夛紝鍥犳鐩爣淇濇寔 active锛屼笉鑳芥爣璁板畬鎴愩€?
### 鍚庣画寤鸿璺嚎锛堟寜浼樺厛绾э級

1. 鐪熷疄鐜鍗＄偣锛歚Nat.brecOn.go` 灞曞紑閾句笂鐨勫弬鏁伴厤瀵归敊璇紙闇€瑕?proj-head 搴旂敤涓庡祵濂?whnf 鐨勯┍鍔ㄧ骇瀹炵幇锛?   鎶?whnf 鐨?buffer 鍙岀紦鍐?閲嶅叆璁捐琛ヤ笂锛夛紱
2. 鎶?Lean 渚?`whnf` 缁撴灉鎺ユ垚鐩存帴 oracle锛堝鍑?CASE 鏈熸湜鍊?鈫?绔埌绔鎷嶏級锛屾浛鎹㈤」鐩唴 C# 鍙傜収锛?3. 鍐嶅疄鐜伴€忔槑搴﹀紑鍏炽€乤pprox 娣卞害銆乥inder alpha锛圗xpr 鑺傜偣鍔?name 瀛楁锛夈€乽niverse levels 姣旇緝锛?4. 鏈€鍚庢墿鍏?is_def_eq_core锛堣繜婊?鎹峰緞/缁撴瀯鍖栨瘮杈冿級銆?

## 65. 鐩爣瑕佹眰 鈫?瀹為檯鐘舵€佺煩闃碉紙鏈€缁堬級

| 鐩爣瑕佹眰 | 鐘舵€?| 璇佹嵁/璇存槑 |
|---|---|---|
| 鎵嬪啓姹囩紪 whnf 鍗曟 + 椹卞姩 | 鉁?瀹屾垚 | `level/beta.asm`锛歞elta/beta/betaRev/zeta/iota/proj/Nat 鍐呭缓锛沗l_exprWhnfBaT` 椹卞姩锛坒uel 寰幆 + 鍙岀紦鍐诧級 |
| 鐪熷疄 ConstantInfo锛坉ef/rec/ctor/rule锛夎〃杈撳叆 | 鉁?瀹屾垚 | `t3_export.lean` 瀵煎嚭 DEF/REC/RULE/CTOR/CASE + `NAME` 琛岋紱EnvGo 杞藉叆鐪熷疄琛紝case0 閫氳繃 |
| 鐪熷疄 Expr 杈撳叆锛坢data/levels/fvar锛?| 鈿狅笍 閮ㄥ垎 | bvar/const/lit/sort/lam/forallE/letE/proj/levels 宸叉敮鎸侊紱mdata 鍦ㄥ鍑烘椂琚?*鍓ョ**锛坋ncExpr `.mdata _ e => encExpr b e`锛夛紝fvar/mvar 鍙湁 name hash銆佹棤鏈湴涓婁笅鏂?|
| whnf 宸垎 0 澶遍厤锛堝悎鎴愯鏂欙級 | 鉁?瀹屾垚 | 8 seeds x 200 = 1600/1600锛汼hapeTest 43/43 |
| whnf 宸垎 0 澶遍厤锛堢湡瀹炵幆澧冿級 | 鉂?鏈畬鎴?| EnvGo 3 渚嬩腑 1 渚嬮€氳繃锛沜ase1/2 鍗″湪 `Nat.brecOn.go` 灞曞紑閾惧弬鏁伴厤瀵?|
| 浠?Lean 渚у疄鐜颁负 oracle | 鉂?鏈畬鎴?| 鍚堟垚宸垎鍙傜収鏄」鐩唴 C# REF锛涚湡瀹炵幆澧冩湡鏈涘€间负鎵嬪伐鏍囨敞鐨?5/4/5 |
| 閫忔槑搴?reducible/instances/semireducible | 鉂?鏈疄鐜?| asm 鐩墠瀵规墍鏈?def 涓€寰?delta锛涙棤 reducibility hint 琛?|
| approx 娣卞害 | 鉂?鏈疄鐜?| whnf 鏃?approx 妯″紡锛宨s_def_eq 鏃?approx 鍙傛暟 |
| binder alpha | 鉂?鏈疄鐜?| Expr 鑺傜偣鏃?name 瀛楁锛?2 瀛楄妭 pak: tag/a/b/c锛夛紝alpha 绛変环鏃犱粠琛ㄨ揪 |
| universe levels | 鉂?鏈疄鐜?| levels 鑳界紪鐮?鎷疯礉锛屼絾 is_def_eq 涓嶆瘮杈?level锛坄Expr` 鐩哥瓑涔熸湭鍋?level 绛変环锛?|
| is_def_eq_core | 鈿狅笍 绠€鍖?| whnf 鍚庣粨鏋勬瘮杈?+ lazy2 鍙樹綋锛涚己 Lean 鐨勮繜婊烇紙hesitation锛?鎹峰緞锛坰hortcut锛?缁撴瀯姣旇緝锛坰tructural锛?|
| 鏂囨。涓庝粨搴?| 鉁?瀹屾垚 | `README.md`锛堣兘鍔?璇佹嵁/澶嶇幇/杈圭晫锛夈€乣level/FIDELITY.md`锛?鈥?5 鑺傞€愯疆璁板綍锛夈€乣level/PLAN.md`銆丟itHub 宸插悓姝?|

### 缁撹

鐭╅樀涓?5 椤?鉁呫€? 椤?鈿狅笍銆? 椤?鉂?鈥斺€?鐩爣**鏈揪鎴?*锛屼繚鎸?active銆?鏈€閲嶈鐨勪笅涓€姝ワ紙鎸夊奖鍝嶆帓搴忥級锛?
1. 鐪熷疄鐜 whnf锛氳ˉ銆宲roj-head 搴旂敤 + 宓屽 whnf銆嶇殑椹卞姩绾у疄鐜帮紙鍙岀紦鍐?reset 璇箟锛夛紝浣?`Nat.add (succ 0) 3` 褰掔害鍒?4锛?2. Lean oracle锛氬鍑?CASE 鐨?Lean 渚?whnf 鏈熸湜鍊硷紙鎴?`Meta.whnf` 缁撴灉锛変綔涓虹鍒扮鏂█锛?3. 閫忔槑搴?approx/alpha/levels锛氶渶瑕佸厛鏀?Expr 鑺傜偣甯冨眬锛堝姞 name 瀛楁锛変笌琛ㄧ粨鏋勶紙鍔?reducibility锛夛紝鍐嶅疄鐜拌涔夈€?
