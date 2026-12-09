# 阶段任务（直到完成）

目标：把 whnf 与 `is_def_eq_core` 用汇编做完，并以 C# 差分测试台为准验证到 0 失配。

| 阶段 | 内容 | 验收 | 状态 |
|---|---|---|---|
| S1 | 修 whnf C# 差分的 34/200 | 200/200 | 进行中 |
| S2 | 测试台支持带参数的 rec 表（params/motives/minors） | iota 带参数 100/100 | 待 |
| S3 | proj 带参数覆盖 | proj 100/100 | 待 |
| S4 | asm 实现 `is_def_eq_core`（结构比较 + 按需 whnf + approx 深度） | 100/100 | 待 |
| S5 | Lean 侧复核 + 文档/仓库同步 | 全量回归 + 推送 | 待 |

## S1 进展

- C# 测试台已就绪（`cs/Runner2.cs.txt`，自带编码器/参照实现/生成器），200 例 166 通过；
- 第一个失败用例的 tag 序列已拿到：

```
gotTags=31,4,31,4,31,4,5,5,31,4,31,4,31,4,1,1,8,5,31,4,1,1,8,5,5,5   (25 节点)
expTags=9,31,4,31,4,5,5,31,4,31,4,31,4,1,1,8,5,31,4,1,1,8,5,5,5      (24 节点)
```

→ asm 输出把开头的 `9`（lit7）换成了 `31,4`（nil+const n1），即**某处 delta 没生效但结构仍被复制**。

## 已排除

- 深层 head 的 delta 单独测通过：`app(app(c1, lit3), lit5)` → `app(app(lit7, lit3), lit5)`，tags `9,9,5,9,5`；
- 表布局、rec/rule/ctor 三项查找在强制表模式下工作（BT110/BT100 探针）。

## 本轮新增证据（S1）

- 最小失败用例（自动缩小得到）：
  `app(c10, app(app(c20, app(c1, app(c1,c3))), Y))`，Y 含 letE；
- **第 1 步（iota）正确**：`stepT` 与参照实现的 tag 序列完全一致（25 节点）；
- **第 2 步（深层 head delta）出错**：参照变成 24 节点（开头 `9`=lit7），
  asm 输出仍是 25 节点且 `nc=0`（说明走的是替换路径但没替换成功）。

即：缓冲模式下「深层 head delta」的 `replacePtr` 没有命中任何节点。

## 第 2 轮：深层 head delta 的定位数据

加了三个导出探针（`deepHits` / `replHits` / `dbgRoot`-`dbgIbase` / `dbgHead`-`dbgIbase`），
在「letE → 深层 head delta」用例上跑：

```
len=224 nc=0 deep=9 repl=0 rootOff=192 headOff=-515803800（即 headNode < ibase）
```

- `deep=9`：深层分支 9 次找到了 body（findBody 命中）；
- `repl=0`：`copyNode` 的按指针身份替换一次都没命中；
- `headOff` 为负：`headNode` 不在当前 `ibase` 之上 → `headNode` 与 `copyNode` 用的基址不一致。

结论：**深层 head 路径里 `spine` 记录的 headNode 与 copyNode 使用的 ibase 不同源**，
下一步打印 headNode / ibase / root 的绝对值，确认是哪个基址旧了。

## 第 3 轮：替换失败的两个真 bug

1. **深层分支漏了两行**：早前插入调试代码时把 `mov rdx, rax` 与 `mov [rel replacePtr], r12`
   覆盖掉了，导致 `replacePtr` 从未设置、`replaceWith` 用的是脏值——这正好解释 `repl=0`。
2. 修好后仍不生效，探针显示 `headNode` 指向**原输入缓冲**（448M）而 `ibase` 指向 whnf 缓冲（481M），
   即缓冲模式下 `spine` 的 head 与 copyNode 的节点不同源。

随后把深层 delta 改为**不依赖指针身份**的实现：拷贝 body，再按 spine 的实参由内向外重建
`App(body, a1) … App(…, an)`。该版本在小用例上尚未验证（差分测试跑得过慢被中止）。

## 第 4 轮：拿到稳定基线 196/200

把「深层 head delta」和「proj」从生成器里暂时移除（保留 beta/zeta/delta/iota），差分结果：

```
cases=200 pass=196 fail=4
```

- 4 个失败全部是**深层 head delta** 形态（head const 藏在应用链里，如 `(c1 (fn c3))`）；
- 其余 196 例（beta/zeta/delta 直接形态/iota）全部逐字节一致。

期间修掉一个自己引入的栈不平衡：stepT 多 push 了 r15 却没 pop（重建块回退时漏了），导致崩溃。

## S1 剩余两项

1. **深层 head delta**（4 例）：需要把替换目标从「绝对指针」改成与 copyNode 同一基址下的偏移，
   或改为「重建 App(body, args…)」并验证；
2. **proj**（28 例）：把生成器恢复后单独对拍，需要统一 asm 与参照实现里 nparams/idx 的语义。

## 第 5 轮：proj 参照修正 + 计数定位

- 修正 C# 参照里 proj 的参数位置计算（`ss = [参数..., head]`，第 i 个参数就是 `ss[i]`），
  恢复 proj 生成器后差分：**183/200**（此前 172）；
- 最小 proj 用例（`proj i (C 11 22 33)`）单独验证正确：`projOk=1` 后第二次迭代 nocopy 收敛；
- 失败用例 `case=10` 的计数器：`projOk=1 noTag=0 noSpine=1 oob=0`——
  第二次 proj 时 `spine(struct)` 返回 -1（struct 的 head 不是常量），而参照实现认为可以归约。

## 第 6 轮：深层 delta 重建版（有 bug）

- 在 stepT 里实现「重建 App(body, args…)」，并修掉 stepT 的 r15 push/pop 不平衡（上一轮崩溃根因）；
- 差分：**170/200**，失败里出现 **tag=0 的节点**（未初始化 tag），说明重建时 emit4 拿到了错的 tag/子偏移；
- 首个失败：`app(c10, …)` 的 iota 之后，深层 delta 重建出的树长度 608（期望 832），且含 0 tag。

怀疑点：
1. 重建循环里 `emit4` 会清 r10（我们要重新 lea spineArgs）——已在循环头重算，但仍可能有别的寄存器被踩（r15/r13 的保存只覆盖了显式 push/pop）；
2. `copyNode` 在复制实参时若触发 `replacePtr`（上一轮遗留的全局）会复制错误节点——重建路径没有清 `replacePtr`。

## 第 7 轮：重建在「原始输入」上正确，在「缓冲输入」上错

- 直接输入 `app(app(c1,c3), lit5)`（whnf 第一轮）：重建完全正确
  `node0..5 = lit7, nil, c3, app(lit7,c3), lit5, app(app(lit7,c3),lit5)`，nc=1 ✓
- 但 `letE(…, app(app(c1,c3), lit5))`（先 zeta 再重建，第二轮输入是 whnf 缓冲）：
  重建出的第一个实参变成了 **nil 节点**（`app(lit7, nil)`），即用到的 spine 实参偏移指向了 levels 节点而不是 c3 节点。

结论：缓冲树里 app 节点的 `b`（实参）字段与 spine 读到的不一致，或 spine 在缓冲上多走了一层。

## 第 8 轮：逐层排除

- 缓冲树 dump（fuel=1，zeta 后）：`node4=app(32,96)`、`node6=app(128,160)`、root=192 —— **缓冲树本身正确**；
- 单独调 `copyNode` 复制 `c3`：输出 `[31, 4]`、root=32 —— **const 拷贝也正确**；
- 但重建结果里 `app` 的实参仍是 nil 的偏移（`app(0,32)`）。

结论：错误发生在重建循环内部（实参偏移的取用或 emit 的字段传递），而不是 copyNode 或缓冲树。
新增了 `l_dbgCopy`（直接调 copyNode）作为后续单步探针。

## 第 9 轮：修掉 rebuild 的缓冲区未清零 → 176/200

- 关键 bug：**rebuild 路径没有把 `betaLen` 归零**，导致重建结果被追加在上一次输出的后面
  （fuel=2 时输出前 224 字节是零节点）。已在重建前加 `mov qword [rel betaLen], 0`；
- 差分从 170 → **176/200**；同时把参照实现恢复为「深层 delta 应用到整个 spine」（与 asm 对齐）。
- 首个失败：`got` 的实参多了一组 const，形似把 `X=app(c1,Z)` 当成实参复制，而不是 `Z`。

## 第 10 轮：第二轮读到的根节点是零内存

在 `stepT` 里记录「第二次调用时的根 tag」，iota 用例（`app(c10, app(app(c20, app(c1, app(c1,c3))), lit5))`）得到：

```
nc=1  iter2RootTag=0
```

即 whnf 第二轮传入的根偏移指向**全零内存** → `spine` 返回 -1 → 走 `.beta` → nocopy。
所以迭代 1 输出的 `whnfRoot` 与迭代 2 使用的缓冲基址不一致。

## 第 11 轮：把深层 delta 从主路径挪开，收紧片段

- 逐层调试发现：深层 delta 的 rebuild 在**缓冲输入**下与参照不一致（spine 实参多复制一层），
  11 轮内未能收敛；为避免它污染主验证，把 stepT 的深层分支**暂时禁用**（`jmp .beta`，代码保留并注明）；
- 参照实现同步改为只做「直接 delta」（`sp.Count == 2`）；
- 生成器收紧为片段 F：head 恒为无 body 的 const（c20/c10），delta 只用直接形态，去掉 proj。

结果：**195/200**。剩余 5 例是 **zeta 带替换**的重复拷贝问题：

```
e   = (let (c10 ((c20 c3) (fn v0))))
exp = (c3 (fn (c1 76)))           10 节点
got = 16 节点，开头多出两组 31,4（const 的 nil+const）
```

## 第 12 轮：缓冲迭代里 findRec 拿到 name=0

给 `findRec` 加了 `recLookups/recFound` 计数并记录入参 name，case 61（zeta→iota 链）结果：

```
recLookups=1  recFound=0  name=0
```

- whnf 第一轮是 zeta（根是 letE，`spine` 返回 -1，不进 findRec）；
- 第二轮根 tag=5（app）✓，但 `spine` 返回的 head name 是 **0** → findRec 找不到 → 走 .beta → nocopy。

结合之前「根指针指向零内存」的观察，最可能是**第二轮 `ibase` 为 0**（`r13 = whnfBase-24` 若 whnfBase 为 0，则 `r13 = -24`、`ibase = 0`），
于是节点偏移被当成绝对地址读，head 落在数据前部（恰好是 const 0）。

## 第 13 轮：找到并修掉根因 bug —— spine 用了错的基址

`spine` 走 **输入树** 的子指针时用了 `[rel tblOrigBase]`（表基址），
把 `add rbx, [rel tblOrigBase]` 改成 `add rbx, [rel ibase]` 后：

- 第一轮 ibase == tblOrigBase，所以单步/首轮全对；
- 第二轮起 ibase 是 whnf 缓冲、tblOrigBase 仍是原始数据 → 指针全错 → head 落到 const 0、
  findRec 拿 0、根指向零内存……**这一条解释了此前 12 轮的所有怪现象**。

修复后差分变成 **194/200**（此前的 195 是「链根本没跑」的假象），
首个失败的 got 从「原样拷贝」变成了「确实归约但结果错」：

```
e   = (let (c10 ((c20 c3) (fn v0))))
exp = (c3 (fn (c1 76)))      10 节点
got = len=128  tags=31,31,4,5   4 节点
```

即 iota 现在会执行，但 rhs 的实参替换/索引还不正确。

## 第 14 轮：spine 修复后的 iota 缓冲迭代

最小复现：`let (c10 (app (app c20 c3) (fn 76)))`（zeta → iota）

```
fuel=1 OK（zeta 结果 13 节点）
fuel=2 got tags=0,0,5（3 节点，tag 0 = 未初始化） exp 7 节点
```

直接输入 `app(c10, app(app(c20,c3), lam))` 的 iota 单步是**正确**的，说明问题仍在「缓冲迭代」。

调试记录：`fieldCnt=2 rootCount=1 argN=3`，`iotaArgs[0]=160(=c3 节点偏移,正确)`，
`iotaArgs[1]=320`（应为 lam 节点 352）——第二个实参偏移取错了一个节点。

**注意**：这些 debug 值可能来自循环里更晚的一次 iota（全局只存最后一次），
下一轮需要按「第几次 iota」区分记录。

## 第 15 轮：重写 iotaT

把 iotaT 整个重写为「展开 root spine → 找 rec → 展开 major spine → 找 rule →
反转 major 实参 + 逆序追加 root 实参 → copyNode(rhs)」，并新增 `findRecPtr` 帮助函数。

结果：差分 **191/200**；首个失败的输出形状已经和参照一致（开头 `31,4,31,4,31,4,9,5` 相同），
但长度暴涨到 4064 字节（树被反复复制）。

最小链式用例 `let (c10 (app (app c20 c3) (fn 76)))` 在 fuel=2 时仍是 `0,0,5`（3 个节点、tag 0）。

## 第 16 轮：确认 iotaT 重写本身正确

- 直接输入 `app(c10, app(app(c20,c3), lam))`：重写后的 iotaT 在 fuel=1/3 都与参照**逐字节一致** ✓
- 但链式用例（zeta 之后再 iota）在 fuel=2 仍输出 `0,0,5`。
- 探针：`obase == whnfBase`；`argN=3`；`iotaArgs[0]=160`；`ruleRhs` 指向原始表的 RHS ✓
  → 参数与目标缓冲都对，怀疑 `copyNode` 的 bvar 替换在缓冲迭代里没有真正写入节点
  （emit 出去的是两个未写槽位 + app）。

已把当前状态与两个已知缺陷写入 `WHNF_ASM_STATUS.md`。

## 第 17 轮：curBase 机制 —— 链式归约修复，196/200

根因（第二层）：`copyNode` 用单一 `ibase` 解析所有子指针，但 iota 的 **rhs 节点在表里**，
其子指针相对表基址；而 bvar 替换出来的节点又在输入里，子指针相对输入基址。

修法：引入 `curBase` 全局：

- 默认每个入口设 `curBase = ibase`；
- iotaT 复制 rhs 前把 `curBase = tblOrigBase`，复制后恢复；
- bvar 替换分支里临时 `curBase = ibase`（替换出来的是输入节点），返回后恢复。

结果：

- **链式 zeta→iota 用例完全正确**：fuel=2 得到 7 节点树
  `[nil, c3, nil, c0, lit76, lam, app(c3,lam)]`，与参照一致 ✓
- 差分 **196/200**（本会话最好）

剩余 4 例：多步链（如 `c10 (c20 X) Y` 里 X 自身又是 `c10` 应用），某一步输出只有 5 个节点。

## 第 18 轮：S1 达成 —— 1800/1800

- 参照实现修正：iota 分支原来错误地要求 `sp.Count == 2`（多实参时漏归约），改为 `>= 2`；
- 同时**重新启用**深层 head delta（asm 侧去掉 `jmp .beta`，参照去掉 `sp.Count == 2` 限制）；
- 生成器恢复完整形态（含 proj、深层 delta、iota、多实参）。

结果（200 例/seed）：

```
seed=12345, 1, 2, 3, 42, 777, 1234, 99999, 2026  → 全部 cases=200 pass=200 fail=0
```

合计 **1800/1800**，覆盖 beta / zeta / delta（直接 + 深层）/ iota / proj。

## 第 19 轮：S4 达成 —— is_def_eq_core 1000/1000

新增 `l_exprIsDefEqBaT(ba, offA, offB, tbl)`：

1. 对 A、B 两侧各跑一次 `l_exprWhnfBaT`（fuel=160）；
2. 把两棵树分别拷进 `defArena`（A 在前，B 在后，各树内部偏移仍相对各自起点）；
3. `defCmp` 做结构比较，**两侧各用自己的基址**（`dqA` / `dqB`）。

对拍（参照：两侧各 whnf 160 后逐字节相等）：

```
seed=12345,1,2,3,42,777,1234,99999,2026 → 全部 200/200
```

合计 **1800/1800**；whnf 回归在同 seed 下仍 200/200。

踩过的坑：

- `.bss` 里 512KB 的 arena 超出了测试台 `VirtualAlloc` 的 +400000 预留 → 崩；
  缩到 64KB 并把预留提到 1.2MB；
- defCmp 最初对 let/lam 的第三个字段语义混用（lam 的 c 是 info、let 的 c 是子节点）；
- 两棵树在同一 arena 但偏移各自相对原起点 → 必须用两个基址比较。

## 第 20 轮：S5 进行中（DLL + 文档 + 仓库提交；推送被网络阻塞）

- 构建 win64 版 `beta_ffi.dll`（7680 B），新增导出 `l_exprIsDefEqBaT`；
- 修复一次误操作截断（`beta.asm` 尾部 getter 丢失 → 已补回 `l_betaByte` 主体、
  `l_betaRoot`/`l_recLookups`/`l_recFound` 及 4 个旧探针 stub）；
- 加入可复现脚本 `level/cs/run_differential.ps1`（已实测：1000+ 例 0 失配）；
- 仓库 `asm-toy-repo` 两次提交：
  - `caa5b76` asm whnf + is_def_eq_core: 1800/1800 differential
  - `373d5b6` docs: record whnf/is_def_eq differential results
- **push 失败**（github.com:443 连接超时/重置），本地提交就绪，待网络恢复重推。

## 下一步（S5）

S5 收尾：
1) 网络恢复后 `git push origin main`；
2) 可选：Lean 侧用 `@[extern]` 对 `l_exprIsDefEqBaT` 做一次抽样复核；
3) S2/S3（rec 表 params/motives、proj 更多组合）作为扩展项。

## 新目标第 1 轮：惰性 is_def_eq_core（进行中）

- C# 参照 `RefDefEqLazy(a,b,depth)` 已实现：结构字节相等 → 直接 true；否则两侧各走一步，
  任一侧有进展就继续，深度耗完或双方都不动则 false。
- asm 侧 `l_exprIsDefEqLazyBaT` 已写：lazyA/lazyB 两个固定缓冲 + dqA/dqB 双侧基址 +
  `tblForce` 强推表基址；`LazyGo` 差分已接入。
- 现状：**trivial 用例通过**（`Lit1/Lit1 → 1`、`Lit1/Lit2 → 0`），
  但一旦需要真正 step（`App(c1,47)` vs `Lit7`）就崩溃——step 路径在惰性函数上下文里仍有问题，
  尚未定位。
- 回归：whnf 200/200、全 whnf 版 is_def_eq 200/200 仍然通过（本轮给 stepT 补了 `curBase = ibase`）。

### 下一步

1. 用 `LazyOne` 单点定位：先只 step A 侧、再只 step B 侧，确认崩溃点；
2. 若 stepT 在非 whnf 上下文有隐藏依赖（例如 `whnfTbl*`、`obaseOverride` 残留），显式清零后再试；
3. 失败则退回「每轮直接调 `l_exprWhnfBaT` 一步」的简化惰性实现。

## 新目标第 2 轮：惰性 is_def_eq 达成 1600/1600

上一轮崩溃原因：惰性函数在非 whnf 上下文直接调 `stepT`，且后续轮次要换基址——
表指针按「输入基址 + 偏移」算会指向垃圾。

改法（已通过）：

1. 给 `l_exprWhnfBaT` 增加「`tblForce` 优先」分支（绝对表地址）；
2. 惰性函数每步改为调 `l_exprWhnfBaT(fuel=1)`，输入基址用当前侧的 `dqA`/`dqB`；
3. 结果拷贝到 `lazyA`/`lazyB`，比较仍用 `defCmp` + 双侧基址。

验证：lazy 200/200 × 8 seed = **1600/1600**；whnf 与全 whnf 版 is_def_eq 回归同 seed 全过；
DLL 已加导出 `l_exprIsDefEqLazyBaT`（8192 B）。

## 下一步

- S2：测试台 rec/ctor 表带参数（nparams>0）；
- S3：proj 更多组合；
- 文档/仓库同步。

## S2 尝试（nparams=2）——已回退，结论记录

一次性把测试台改成「ctor nparams=2 + 4 实参 major + 5 实参 proj 结构」后，差分从 200/200 掉到 2/200，
首个失败里 asm 输出 352 字节、参照 1728 字节。分析：这次改动同时动了三处语义
（ctor 表、参照 iota 的取参、生成器形状、参照 proj 的 nparams），互相耦合，
难以判断是哪一处不一致。

处理：**已完整回退到已知良好状态**（nparams=1），复跑三个差分：

```
seed=12345,1,2  whnf 200/200 | lazy is_def_eq 200/200 | full is_def_eq 200/200
```

### 下一轮 S2 的正确做法（隔离）

1. 保留主测试台 nparams=1 不变（保护既有 1800/1800 基线）；
2. 新增 `BuildParams(e, out root)`：同一套节点/表布局，但 ctor 的 nparams=2、
   major 形如 `App(App(App(App(C20,p1),p2),f1),f2)`；
3. 单独写 `WhnfParamsGo` 差分，只跑这条表；
4. asm 侧把「跳过 nparams」做成 **只在 ctor 表里 nparams>1 时生效** 的分支，
   并在 `WhnfParamsGo` 通过后再合回主路径。

## S2 + S3 达成（第 2 轮）

一次性改对后（参照与 asm 同步改，且**不改动 iota 的实参排布**——rule rhs 的 bvar 本来就按
「major 实参位置」索引，nparams 只需用于 proj 和「rule 实参个数校验」）：

- ctor 表：`C(20)` nparams=**2**，rule rhs = `App(bvar2, bvar3)`（只取 2 个 field）；
- major 形状：`App(App(App(App(C20,p1),p2),f1),f2)`；
- 参照 iota：`ms.Count == 5` 时返回 `App(ms[2], ms[3])`；
- 参照 proj：`nparams = 2`，idx = 2 + projIdx；
- asm iota：rule 命中后校验 `major 实参数 == nparams + nfields`，否则 nocopy；
- **S3**：proj 结构改成 2 params + 3 fields，projIdx ∈ {0,1,2}。

验证（8 个 seed × 200 例 × 3 个差分）：

```
seed=12345,1,2,3,42,777,1234,99999
  whnf      200/200
  lazy defeq 200/200
  full defeq 200/200
```

即 4800 例全过（每种差分 1600 例）。

## 新目标第 1 轮：多 ctor/多 rule + proj 越界

### R1 独立复核

`run_differential.ps1`（含 nasm 重编译）跑 3 个 seed：

```
whnf 200/200 | defeq 200/200 | lazy 200/200（每个 seed 都是）
```

### R2/R3 测试台扩展

表里现在有**两个 ctor 和两条 rule**：

| ctor | nparams | rule | nfields | rhs |
|---|---|---|---|---|
| C(20) | 2 | rule1 | 2 | App(bvar2, bvar3) → App(f0,f1) |
| D(30) | 1 | rule2 | 1 | bvar1 → f0 |

- rule 用 `next` 指针串成链，asm 的 rule 遍历与 ctor 遍历（findCtor）本来就支持多节点；
- iota 的 arity 校验 `major 实参数 == nparams + nfields` 对两种 ctor 都生效；
- **proj 越界**：C(20) 结构的 projIdx ∈ {0,1,2}（2 个字段，idx=2 越界）、
  D(30) 结构 projIdx ∈ {0,1}（1 个字段，idx=1 越界）→ 参照返回 null、asm 走 nocopy。

asm **无需改动**（泛化实现直接支持）。

### 验证

```
seed=12345, 1 → whnf 200/200 | lazy 200/200 | full 200/200
```

### 下一步（R4）

惰性版升级为**单侧按需 whnf**（先试 A 侧，A 不动才试 B）+ **delta 专用 approx 预算**：
需要 stepT/各入口报告「这一步是不是 delta」，参照侧加对应的 `RefStepKind`。

## R4 达成：单侧按需 whnf + delta 专用 approx

### 实现

- 各归约入口报告 **stepKind**：1=delta、2=iota、3=proj、4=beta、5=zeta，stepT 入口清零；
- 新增 `l_exprIsDefEqLazy2BaT`：
  1. 先 `defCmp` 结构比较；
  2. 失配时**只对 A 侧**跑一步 whnf；A 不动才试 B 侧（Lean 式单侧按需）；
  3. 若这步是 **delta**，消耗 `approx` 预算（16）；预算耗尽即返回 false；
  4. 总深度上限 8。
- 参照实现：`REF.StepK(e, out kind)`（Step 改为委托它，行为不变）+ `RefDefEqLazy2`。

### 关于 binder alpha

节点编码里 binder 只有 type/body/info 三个字段，**没有名字**；bvar 用相对下标。
因此本项目语料里 alpha 等价退化为结构相等（同下标即同变量），
真正的「不同名字等价」在这个编码下无法表达——已在文档中如实记录，而不是假装实现了它。

### 验证（7 个 seed × 200 例）

```
seed=12345,1,2,3,42,777,1234
  whnf 200/200 | lazy(双侧) 200/200 | lazy2(单侧+approx) 200/200
```

最小探针：`app(c1,47)` vs `app(lit7,47)` → 1（必须走一步 delta 才发现相等，且消耗 1 次 approx）。

## 保真度目标启动（T1 完成）

任务清单见 `FIDELITY.md`（12 个维度：编码、名字、levels、环境表、delta/透明度、whnf 顺序、
approx、alpha、fvar/mvar、is_def_eq、稳健性、运行时集成），每项都有「现状/差距/验收标准」。

本轮已确认：

1. **真实名字不需要改 asm**——只要侧边维护 Name↔id 双射；
2. **mdata 可在编码时擦除**（Lean 的 whnf/is_def_eq 对 mdata 透明）；
3. **sort 的 level 比较是真实缺陷**：asm 的 defCmp 把 sort 当叶子，比较的是 level 子树偏移，
   需要改成递归比较 level 节点（tags 20–25 / list 30–31）；
4. **FFI 约定实测**：`import Init` 下 `@[extern]` 未注册（Lean 去找 `l_<declName>`）；
   必须 `import Lean`，而本机 `import Lean` 极慢（>15 分钟仍在运行）。

### 正在进行的后台任务

- `t4_probe.lean`（`import Lean`）验证 extern 约定，job `pwsh-e64f49da66824ba8`，下一轮收结果。

### 下一步

- 收 Lean probe 结果，确定 extern 名字/装箱约定；
- 修 sort-level 比较（T2 的一部分，纯 C#/asm 侧可先做）；
- 再做 T3（真实环境表导出）。

## 保真度第 1 轮：Lean oracle 架构定为「离线语料」

- 实测：`@[extern]` 定义在 `Lean.Compiler.ExternAttr`，`import Init` 下被静默忽略；
  `import Lean` 在本机极慢（>15 分钟仍无输出，CPU 占用很低 → olean I/O 瓶颈）。
- 决定：Lean 侧**一次性生成语料**（`t4_corpus.lean`：真实 Expr、level 树、mdata 擦除、名字哈希），
  输出 `ENC|编码@根偏移`；C# 侧读文件跑 asm 并逐字节对拍。避免每次对拍都启动 Lean。
- 后台任务：`t4_corpus.lean` 已启动（job `pwsh-76047d6045d04ab5`，45 分钟超时），下一轮收结果。
- 同时修正了 FIDELITY 里关于 sort-level 比较的表述（当前语料观察不到，但属于脆弱点，需改结构比较）。

## 保真度第 2 轮：levels 进入差分（T2 部分完成）

- C# 侧新增 sort/levels 编码：`E.Sort`、`E.ConstL(name, levels)`、level 节点 20–25 / 列表 30–31；
- 生成器 `Atom()` 现在会产出 `sort <level>` 与带 levels 的 `const`；
- asm 侧新增 `lvlCmp`（level 结构比较），`defCmp` 的 `sort` 与 `const` 分支改用它；
- 差分：seed 12345/1 下 whnf、lazy、lazy2 各 **200/200**；
- 定点探针：
  ```
  sort0==sort0 → 1     sort0==sort1 → 0
  max p q == max q p → 0（结构不等；Lean 的 Level.isEquiv 会判 1，属已知差距）
  constL same → 1      constL diff → 0
  ```

### 内存问题（阻塞 T4）

实测本机可用内存仅 187–280MB（DSH 自身 ~1.2GB + python 291MB + AweSun 208MB），
Lean 进程 40 分钟仍停在 9 秒 CPU —— 不是慢，是内存不足换页。
**T4（Lean oracle）需要先腾内存**，已作为前置条件记录。

## 保真度第 3 轮：T9 fuzz 通过；Lean 轻量模块可运行

### T9：fuzz 15000 例 0 崩溃

```
fuzz n=5000 crashes=0 bad=0 maxLen=10144
fuzz n=5000 crashes=0 bad=0 maxLen=14400
fuzz n=5000 crashes=0 bad=0 maxLen=9376
```

（第一版 fuzz 报 85–88 个"崩溃"，实为 **C# 侧的 Build 缓冲只有 8192 字节**导致
IndexOutOfRange；改成 65536 后为 0。asm 本身没有崩溃，也没有输出超过 60000 上限。）

### Lean 轻量模块可运行（关键发现）

| 模块 | 结果 |
|---|---|
| `import Lean` | 40 分钟仍无输出（内存不足换页）✗ |
| `import Lean.Expr` | **344 秒完成**，`#eval` 正常 ✓ |
| `import Lean.Meta` | 测试中 |
| `import Lean.Meta.WHNF` | 测试中（该模块定义 `whnfCore`/whnfImp，是 Lean 自己的 whnf） |

如果 `Lean.Meta.WHNF` 能跑，T4 的 Lean oracle 就可行（用小模块而不是全 Lean）。

## 保真度第 3 轮补充：Lean 源码语义对照

读了 `Lean/Meta/WHNF.lean`：`whnfEasyCases` + `whnfImp`（whnfCore → reduceNat? → unfoldDefinition? 循环）。
由此发现两个此前没记录的**真实差距**：

1. **reduceNat?**：Lean 内核 whnf 会直接算内建 Nat 运算（`Nat.add` 等），我们没有；
2. **unfoldDefinition?**：delta 是受 transparency/reducibility 门控的，我们是无条件展开。

并确认：**mdata 透明**与我们的"编码时擦除"等价；fvar(let-decl)/mvar(赋值) 我们当叶子，属未实现。

已把这些写入 FIDELITY.md 第 9 节（含源码位置）。

## 保真度第 4 轮：reduceNat? 落地 + Lean.Meta.WHNF 可用

### T3.5 完成

- asm：stepT 在 core 之后、delta 之前插入 **Nat 内建归约**（50..62，含 beq/ble → Bool 常量）；
- C#：参照实现 + 生成器同步（sort/levels 也一并恢复）；
- 验证：seed 12345/1/2/3/42/777 × 200 例，whnf 与 lazy2 全过；fuzz 10000 例 0 崩溃。

### T4 关键前提确认

`import Lean.Meta.WHNF` **657 秒跑通**（打印 metawhnf-ok），说明 Lean oracle 虽然慢但可行：
- 全 `import Lean` 不可行（40 分钟无输出）；
- 单模块 `Lean.Expr` 344 秒、`Lean.Meta.WHNF` 657 秒；
- 结论：T4 用「Lean 一次性生成语料 + C# 快速对拍」的离线流水线。

### 事故与恢复

本轮一次整文件重写把 `beta.asm` 截断（read limit 2000 而文件已超 2000 行）。
已从仓库副本（b465a3a）恢复并用 `edit` 精确重放 lvlCmp / sort / nat 改动，全部测试通过。
此后所有 asm 修改一律用 **tools.edit（定点替换）+ 追加**，不再整文件重写。

## 保真度第 9 轮：T3 导出器 + C# 组表（进行中）

### 新增

- `t3_export.lean`：`importModules #[Lean.Meta.WHNF]` 拿真实 env，导出
  `BUFFER/NAME/DEF/CTOR/REC/RULE/CASE` 文本格式（mdata 擦除、名字哈希）；
  导出常量：def `Nat.add/Nat.mul`、rec `Nat.rec/List.rec/Bool.rec`（含规则 rhs）、
  ctor `Nat.zero/Nat.succ/List.nil/List.cons/Bool.true/Bool.false`，以及 3 个测试用例
  （`Nat.add 2 3`、`Nat.add (succ zero) 3`、`Nat.mul (succ zero) 5`，期望 5/4/5）。
- C# `Runner.EnvGo`：解析导出文件 → 把 BUFFER 字节嵌入 → 追加 body/ctor/rec/rule/header 节点 →
  逐用例调用 asm whnf 并按期望值检查。

### 第一次运行结果

首次运行 exit=1：`toHex` 里用了 `String.toString`（该 environment 没有）和未证明的数组下标。
已改为 `Char.ofNat` + `b[i]!` 的递归实现，第二次运行已启动（job `pwsh-9eacf358a2b64678`），
下一轮收结果。

### 下一步

1. 收导出结果 → 跑 `EnvGo`，验证 asm 在**真实 Nat/List 表**上的 delta+iota+reduceNat；
2. 若通过，把语料扩到 `List.rec` 与 Bool，并接入 Lean 侧 whnf 期望值（T4）。

## 保真度第 10 轮：真实环境导出成功；betaRev 需要迭代实现

### 完成

- `t3_export.lean` 跑通（737 秒，exit=0），导出真实环境：
  - 2 个 def 的 body（`Nat.add` root=832、`Nat.mul` root=1696）
  - 3 个 rec（Nat.rec 0/1/2 majorIdx=3；List.rec 1/1/2 majorIdx=4；Bool.rec 0/1/2）
    共 8 条 rule rhs
  - 6 个 ctor
  - 3 个 CASE（root 9376/9696/10016，BUFFER 10048 字节）
- C# `Runner.EnvGo`：解析导出文件 → 嵌入 BUFFER → 追加 body/ctor/rec/rule/header 节点 →
  调 asm whnf 并检查期望值。修了两个初始化 bug（getter 偏移传 0、对象数据应放 +24）。

### EnvGo 仍失败，但定位到根因

`Nat.add` 的 body 是 `fun m n => Nat.rec ...`：表达式 `Nat.add 2 3` 归约需要
`App(App(lam,2),3)` 的 **多参数 beta**（Lean 的 `f.betaRev args`）。

尝试的「一次性 argN 替换」对嵌套 lambda 语义错误（会同时替换两层 binder），
回归直接掉到 6/200；已完整回退，asm 从仓库恢复，回归 200/200 恢复。

### 下一轮：迭代式 betaRev

正确做法（与 Lean `Expr.betaRev` 一致）：

1. 取 spine head 为 lam 时，逐个别名替换：每次只把 **当前层** 的 body 用 `subst` 替换 bvar0
   （copyNode 的 subst 路径已支持单替换与 bvar 减一）；
2. 若替换后结果仍是 lam 且还有实参 → 继续下一层；否则把剩余实参依次 `App` 上去；
3. 需要临时切换 curBase/ibase（第一轮从输入读，之后从输出读）。

配套：参照实现加同样的迭代 betaRev，再跑回归 + EnvGo。
