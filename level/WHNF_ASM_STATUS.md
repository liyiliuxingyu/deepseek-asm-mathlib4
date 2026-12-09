# 固定用例套件：6/10 通过，iota / proj 通过 whnf 循环时失败

## 套件结果（`whnf_suite.lean`，确定性的 10 个用例）

```
PASS beta          app(lam x.bvar0, lit5)        -> lit5
PASS zeta          letE v=lit1 body=bvar0        -> lit1
PASS delta         const n1                      -> lit7
PASS delta-app     app(const n1, lit5)           -> app(lit7, lit5)
PASS nested-beta   三层 lam 嵌套                  -> const n3
PASS zeta-beta     letE(.., app(lam,lit5), bvar0) -> lit5
FAIL iota          app(R, C n1 n1)               -> 期望 app(lit7,n1)
FAIL iota-plain    同上
FAIL proj          proj 1 (C p a b)              -> 期望 b
FAIL proj-lit      proj 0 (C 4 9)                -> 期望 4
```

## 关键定位

- beta/zeta/delta（含 app-const delta）全部通过；
- **iota / proj 失败**，而它们在**单步**测试（`step_test.lean`，10/10）里是通过的；
- 单步测试用的是**无头部**的单链表表，whnf 套件用的是**带头部 60** 的合并表；
- 因此问题在「带头部表 + whnf 循环（forced 模式）」这条路径。

`findBody`（`+8`）在 forced 模式下工作正常（delta-app 通过），
但 `findRec`（`+24`）与 `findCtor`（`+16`）在 forced 模式下未命中，
导致 stepT 退化成 `.beta`（iota 走 nocopy）或 proj 取错字段（nparams=0）。

## 下一步（内存恢复后）

在 C# 里用与 `mkTables` **完全同序**的字节（body → ctor → bvar → rhs → rule → rec → header）
构造 iota 用例，打印 `recHits`/`bodyHits`，确认是 findRec 未命中还是 stepT 提前走了 `.beta`。

## 环境备注

本轮 Lean 运行时机器只剩 250 MB 空闲，三个 lean 进程全部阻塞（CPU 十几秒），
套件带计数器的版本未能跑完；已清理进程，空闲恢复到 711 MB。

---

## 最新状态（第 16 轮，2026-12-09）

### 已验证正确（逐字节对比 C# 参照）

| 能力 | 证据 |
|---|---|
| level is_equivalent / is_geq | 50k/50k |
| Expr 结构相等 | 1000/1000 |
| beta / zeta / delta（直接形态）单步 | 差分中通过 |
| **iota 直接输入（whnf 第一轮）** | `app(c10, app(app(c20,c3), lam))` → `app(c3, lam)`，fuel=1..3 全对 |
| 多步 whnf 链 | ❌ 见下 |

### 已知缺陷

1. **缓冲迭代（第二圈起）错误**：whnf 第一轮 zeta 产出 13 节点树正确，
   第二轮 iota 输出 `0,0,5`（3 个节点、tag 0 = 未写入内存）。
   直接调用 iota 同一表达式却完全正确 → 差异只在「输入来自 whnf 缓冲」。
2. 深层 head delta（head const 藏在应用链里）：rebuild 路径暂停用，参照也只做直接 delta。
3. proj：简单形态通过，嵌套形态未对齐。

### 本轮修掉的真 bug

`spine` 在遍历**输入树**子指针时用了 `tblOrigBase`（表基址）而不是 `ibase`。
第一轮两者恰好相等所以看不出；第二轮起指针全错——这一条解释了此前 12 轮的
所有怪现象（headNode 与 ibase 不同源、findRec 收到 name=0、根指向零内存等）。

### 下一步

定位「输入来自缓冲时 iota 写 0」：在 `.iro_done` 对比 `obase` 内已写字节数与预期，
并检查 `copyNode` 的 bvar 替换分支在缓冲迭代里是否被走到。

---

## S1 封板（第 18 轮）

**C# 差分测试台：200/200 × 9 个 seed = 1800/1800 全过。**

生成器覆盖：beta、zeta、delta（直接形态 + 深层 head delta）、iota（含多实参）、proj（nparams=1）。

最后修掉的三处：

1. `spine` 遍历输入树用错基址（`tblOrigBase` → `ibase`）；
2. `copyNode` 引入 `curBase`：结构子指针按「当前基址」解析，rhs 用表基址、bvar 替换用输入基址；
3. iotaT 重写（展开 spine → rec → major → rule → 反转实参 → copyNode(rhs)），
   参照实现的 iota 分支去掉错误的 `sp.Count == 2` 限制。

复现命令：

```powershell
# 编译 whnf.bin 后
[Runner]::Go($blob, $offs['l_exprWhnfBaT'], $offs['l_whnfRoot'], $offs['l_whnfByte'], $offs['l_noCopyVal'], 200, <seed>)
```

---

## 惰性 is_def_eq_core（新阶段）

`l_exprIsDefEqLazyBaT(ba, offA, offB, tbl)`：

1. 先 `defCmp` 做结构比较（相同即 true）；
2. 不同时报 `depth`（默认 8）内两侧各跑 **whnf 一步**（`fuel=1`），任一侧有进展就继续；
3. 双方都不动或深度耗尽 → false。

实现要点：

- 两侧结果分别拷进固定缓冲 `lazyA` / `lazyB`，比较时用 `dqA`/`dqB` 两个基址；
- 每步 whnf 用 `tblForce` 强推**绝对表地址**（因为后续轮次的输入基址不再是原始对象）；
- 为此给 `l_exprWhnfBaT` 增加了「tblForce 优先」分支。

结果（C# 差分，参照 `RefDefEqLazy` 同语义）：

```
seed=12345,1,2,3,42,777,1234,99999 → lazy 200/200 全过
全 whnf 版 is_def_eq 与 whnf 回归：同 seed 下仍 200/200
```

最小探针：

| a | b | 结果 |
|---|---|---|
| `Lit 1` | `Lit 1` | 1 ✓ |
| `app(c1,47)` | `Lit 7` | 0 ✓ |
| `app(c1,47)` | `app(lit7,47)` | 1 ✓（需要 1 步 whnf 才能发现相等） |

---

## 最终状态（S2/S3 后）

测试台的合成表：ctor `C(20)` nparams=2、rule nfields=2（rhs 用 bvar2/bvar3）、
major 形如 `C20 p1 p2 f1 f2`、proj 结构 2 params + 3 fields。

| 差分 | 语料 | 结果 |
|---|---|---|
| whnf（beta/zeta/delta 含深层/iota/proj） | 200 × 8 seed | **1600/1600** |
| is_def_eq_core（全 whnf 版） | 200 × 8 seed | **1600/1600** |
| is_def_eq_core（惰性版） | 200 × 8 seed | **1600/1600** |

复现：

```powershell
.\cs\run_differential.ps1 -Nasm <nasm.exe> -Cases 200 -Seeds 12345,1,2,3,42,777,1234,99999
```

## 惰性 v2（单侧按需 + approx）

`l_exprIsDefEqLazy2BaT`：结构比较 → 只试 A 侧一步 → A 不动再试 B → delta 步消耗 approx（16）→ 深度 8。

| 差分 | 结果 |
|---|---|
| whnf | 200/200 × 7 seed |
| 惰性 v1（双侧） | 200/200 × 7 seed |
| 惰性 v2（单侧 + approx） | 200/200 × 7 seed |

表：两个 ctor（C20 nparams=2/nfields=2、D30 nparams=1/nfields=1），proj 含越界用例。

注意：binder 的 alpha 等价在当前节点编码下退化为结构相等（无名字字段），未单独实现。
