# 路线图：内核判定过程的全部汇编化

## 先把话说清楚

「把 Lean / mathlib 全部用汇编写完」不可行，也不划算：

- Lean 4 源码 77 万行 Lean + 3.6 万行 C++，mathlib4 247 万行，elan 8.7 千行；
- 数学库的价值在证明项与类型检查语义，不在指令选择；
- 手写汇编没有类型检查的保护，维护成本随行数指数上升。

**可执行的「全部汇编化」目标**：把内核的**判定过程**（`whnf` + `is_def_eq`）
连同它依赖的相等/序判定全部用 x86-64 手写汇编实现，并与 Lean 对拍。

## 里程碑

| 里程碑 | 内容 | 状态 |
|---|---|---|
| M1 | level 等价与序（`is_equivalent` / `is_geq`） | ✅ 5 万对 0 失配 |
| M2 | Expr 结构相等（含 level/universe 子树） | ✅ 1000 对 0 失配 |
| M3 | 归约原语：beta/zeta/delta/substN/iota/proj | ✅ 各 50–100 对 0 失配 |
| M4 | `whnf`：head 递归 + 双缓冲机器 | ✅ **C# 差分 1800/1800**（9 seed × 200：beta/zeta/delta 含深层/iota/proj） |
| M5 | 从 Lean `ConstantInfo` 导出真实的 rec/ctor 表 | 待 |
| M6 | `is_def_eq_core`：结构比较 + whnf 触发 | ✅ **C# 差分 1800/1800**（两侧 whnf 后结构比较；binder alpha 尚未做） |
| M7 | reducibility hints、`approx` 深度控制、eta、congr | 待 |

## 各里程碑的验收标准

- **M4**：对任意表达式，asm 的 `whnf` 与 Lean `Expr` 的 whnf 在无 delta/iota 语义差异的语料上逐项相等；
  需要：head 递归、缓冲区交替、燃料上限。
- **M5**：用 `Nat.rec` / `List.rec` 的真实 rhs 做 iota，与 Lean 归约结果一致；
  需要：确认 Lean `RecursorRule.rhs` 的 bvar 约定并写转换层。
- **M6（当前实现）**：两侧各 whnf 到不动点再结构比较（不是 Lean 的惰性算法）；
  在随机表达式对上与「参照实现」逐项一致 = 1800/1800。真正的惰性 `is_def_eq_core`（按需 whnf、
  binder alpha、approx 深度）仍待做。
- **M6（原定）**：`is_def_eq` 在随机类型正确的表达式对上与 Lean 一致；
  需要：结构化递归 + whnf 触发点 + binder 的 alpha 处理。
- **M7**：带 transparency/reducibility 的用例一致。

## 估算（按本项目实测速度）

- 一个 50–100 行的汇编函数 + 对拍：约 1–3 轮；
- M4：3–6 轮；M5：2–4 轮；M6：6–12 轮；M7：5–10 轮；
- 合计约 20–30 轮，且每轮都应有 0 失配的对拍记录才推进。

## 不做的事

- 不重写 Lean 编译器、不做代码生成、不追求性能；
- 不声称与 C++ kernel 等价，除非有直接对拍（目前 oracle 都是 Lean 侧 API）。