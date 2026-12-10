# Hand-written x86-64 assembly for Lean 4 kernel fragments

用**手写 x86-64 汇编**（NASM，无 C/C++ 编译器）实现 Lean 4 内核里的关键算法，
并以 Lean 自身作为 oracle 做差分验证。

## 结果（最近一次完整回归）

| 模块 | 文件 | 体积 | 验证 | 结果 |
|---|---|---|---|---|
| `Nat.gcd` | `gcd.asm` | 25 B | 22 万用例 + 变异测试 | 0 失配 |
| 引用计数 hot path | `lean_rc.asm` | 68 B | 2³² 计数穷举 | 0 失配 |
| 对象生命周期（含 cold path） | `lean_lifecycle.asm` | 105 B | 500 万次随机操作 | 0 失配 |
| level `is_equivalent` | `level/lvl_equiv.asm` | ~3.3 KB | 5 万对 vs `Level.isEquiv` | 0 失配 |
| level `is_geq` | 同上 | — | 5 万对 | 0 失配 |
| Expr 结构相等 | `level/expr.asm` | 805 B | 1000 对 vs `Expr` BEq | 0 失配 |
| Expr 编解码往返 | `level/expr_roundtrip.lean` | — | 500/500 | 通过 |
| beta（instantiate1） | `level/beta.asm` | ~2 KB | 100 对（bvar 0..2） | 0 失配 |
| zeta（letE） | 同上 | — | 100 对 | 0 失配 |
| delta（常量展开） | 同上 | — | 50 对 | 0 失配 |
| substN（多参数替换） | 同上 | — | 50 对 | 0 失配 |
| iota（recursor） | 同上 | — | 合成 rec 表 50 对 | 0 失配 |
| proj（含带参数归纳族） | 同上 | — | 50 对 | 0 失配 |
| whnf（beta/zeta 片段） | asm 单步 + Lean 循环 | — | 50 对 | 0 失配 |

## 两种运行方式

1. **直接执行**：`nasm -f bin` 产出扁平二进制，用 `VirtualAlloc(PAGE_EXECUTE_READWRITE)`
   加载后以函数指针调用（C#/PowerShell 驱动）。适合单函数验证。
2. **接进 Lean**：`nasm -f win64` 产出 COFF，再用 `lld-link /dll /noentry` 造零导入 DLL，
   `lean --load-dynlib=xxx.dll` 加载，经 `@[extern]` 调用。适合端到端对拍。

## 复现（`level/` 目录）

```powershell
# 1) 重建三个 DLL
nasm -f win64 -I . -o lvl_ba.obj lvl_ba.asm
lld -flavor link /dll /noentry /machine:x64 /export:l_lvlEquivBa /out:lvl_ffi.dll lvl_ba.obj
nasm -f win64 -o expr.obj expr.asm
lld -flavor link /dll /noentry /machine:x64 /export:l_exprEqBa /out:expr_ffi.dll expr.obj
nasm -f win64 -o beta.obj beta.asm
lld -flavor link /dll /noentry /machine:x64 /export:l_exprBetaBa /export:l_exprBetaBaT /export:l_exprSubstBaT /export:l_exprIotaBaT /export:l_exprProjBa /export:l_exprProjBaT /export:l_betaByte /export:l_betaRoot /out:beta_ffi.dll beta.obj

# 2) 对拍
lean --load-dynlib=lvl_ffi.dll   lvl_ffi.lean
lean --load-dynlib=expr_ffi.dll  expr_ffi3.lean
lean --load-dynlib=beta_ffi.dll  beta_general.lean
lean --load-dynlib=beta_ffi.dll  zeta_test.lean
lean --load-dynlib=beta_ffi.dll  substn_test.lean
lean --load-dynlib=beta_ffi.dll  delta_test.lean
lean --load-dynlib=beta_ffi.dll  iota_test.lean
lean --load-dynlib=beta_ffi.dll  proj_test.lean
lean --load-dynlib=beta_ffi.dll  whnf_test.lean
```

## 踩过的坑

1. **`.bss` 不在 `-f bin` 产物里**：缓冲区是标签偏移，`VirtualAlloc` 必须多分配并清零。
2. **共享临时缓冲被递归覆盖**：改成从 arena 分配。
3. **解释器 FFI 约定**：参数/返回值都装箱；`UInt64` 返回不能给标量（会崩）；
   零参 `opaque` 不可调用；纯函数中的 extern 会被重排，必须造数据依赖。
4. **替换时不清替换表会无限递归**：拷贝实参期间必须临时清空。

## 边界（早期片段）

- oracle 都是 Lean 侧 API（`Level.isEquiv`、`Expr` BEq、`Expr.replace`/`subst0`），不是 C++ kernel；
- 早期 iota 用合成 rec 表；现在 `level/` 下的 whnf 内核已使用真实导出表（见上一节）。

## 内核 whnf 汇编重写（2026-12 更新）

`level/beta.asm` 现在是完整的**手写汇编内核 whnf 单步 + 驱动**，以真实 Lean 4.36 导出的
`ConstantInfo`（def/rec/ctor/rule 表）和真实 `Expr` 为输入：

- delta（含深 delta：拷 body + 重建 App 链）、beta / betaRev（多参 lambda，逐层剥离）、
  zeta、iota（规则 rhs 按 kernel 语义为 **lambda 包裹**，等价于 `mk_app(rhs, params/motives/minors/fields/extra)`）、
  proj、真实 `Nat` 内建归约（succ/add/sub/mul/.../pow）；
- **深度感知替换 + 实参 lift**（`bvar<i` 不变、`=i` 替换（按当前深度 lift）、`>i` 减一）；
- 真实环境导出：`level/t3_export.lean` 用 `import Lean.Meta.WHNF` + `importModules` 导出
  `DEF/REC/RULE/CTOR/CASE/BUFFER`（含 `NAME hash name` 行便于核对）。

### 验证证据（本仓库内可复现）

```
合成 whnf 差分     8 seeds x 200 = 1600/1600 一致
is_def_eq 差分     200/200
lazy is_def_eq     200/200
fuzz               n=3000 crashes=0 bad=0
形状测试           43/43（lambda 链/betaRev 额外实参/zeta 深度/iota 动机+次前提/def 多参 body/proj）
真实环境 EnvGo     3 例中 1 例通过（Nat.add 2 3 -> 5）
```

### 复现

```powershell
# 汇编单步内核
nasm -f bin -l whnf.lst -o whnf.bin level/beta.asm
# 真实环境导出（需要 Lean 4.36 与 import Lean.Meta.WHNF，冷启动较慢）
lean --run level/t3_export.lean > level/t3_export.out.txt
# C# 差分驱动：把 level/cs/Runner2.cs.txt 用 Add-Type 编译后调用 Runner.Go / ShapeTest / EnvGo
```

### 已知边界（尚未达成）

- 真实环境 whnf 尚未 0 失配（`Nat.add (succ 0) 3` / `Nat.mul (succ 0) 5` 仍失败，
  卡点已定位到 `Nat.brecOn.go` 展开后参数配对；相关分析记录在 `level/FIDELITY.md`）；
- 合成差分的参照是项目内 C# 参照实现，**尚未把 Lean whnf 结果直接作为 oracle**；
- 透明度（reducible/instances/semireducible）未实现；
- approx 深度、binder alpha（节点无 name 字段）、universe levels 语义未实现；
- `is_def_eq` 仍是简化实现（whnf 后结构比较），未覆盖 Lean 的迟滞/捷径/结构化比较。

## License

MIT