# run_differential.ps1 -- 编译手写汇编 whnf 并在 C# 差分测试台上对拍
# 用法: .\run_differential.ps1 -Nasm <nasm.exe 路径> [-Cases 200] [-Seeds 12345,1,2]
param(
  [Parameter(Mandatory=$true)][string]$Nasm,
  [int]$Cases = 200,
  [int[]]$Seeds = @(12345, 1, 2, 42)
)
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$level = Split-Path -Parent $here
Push-Location $level
try {
  & $Nasm -f bin -l whnf.lst -o whnf.bin beta.asm 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0) { throw "nasm 失败" }
  "built whnf.bin"
  $cs = [System.IO.File]::ReadAllText("$here\Runner2.cs.txt", [System.Text.Encoding]::UTF8)
  $cp = New-Object System.CodeDom.Compiler.CompilerParameters
  $cp.GenerateInMemory = $true
  @('System.dll','System.Core.dll','mscorlib.dll') | ForEach-Object { [void]$cp.ReferencedAssemblies.Add($_) }
  Add-Type -TypeDefinition $cs -CompilerParameters $cp -Language CSharp
  $blob = [System.IO.File]::ReadAllBytes("$level\whnf.bin")
  $offs = @{}; $pending = $null
  foreach ($line in [System.IO.File]::ReadAllLines("$level\whnf.lst")) {
    if ($line -match '^\s*\d+\s+([A-Za-z_][A-Za-z0-9_.]*):\s*$') { $pending = $Matches[1]; continue }
    if ($pending -and $line -match '^\s*\d+\s+([0-9A-F]{8})\s') { $offs[$pending] = [Convert]::ToInt32($Matches[1],16); $pending = $null }
  }
  [Runner]::Init($blob, $offs['l_exprWhnfBaT'], $offs['l_whnfRoot'], $offs['l_whnfByte'], $offs['l_noCopyVal'])
  [Runner]::InitDeq($offs['l_exprIsDefEqBaT'])
  [Runner]::InitDeqLazy($offs['l_exprIsDefEqLazyBaT'])
  [Runner]::InitDeqLazy2($offs['l_exprIsDefEqLazy2BaT'])
  foreach ($s in $Seeds) {
    $w = [Runner]::Go($blob, $offs['l_exprWhnfBaT'], $offs['l_whnfRoot'], $offs['l_whnfByte'], $offs['l_noCopyVal'], $Cases, $s)
    "whnf  seed=$s -> " + (($w -split "`n")[0])
    $d = [Runner]::DefEqGo($blob, $offs['l_exprIsDefEqBaT'], $Cases, $s)
    "defeq seed=$s -> " + (($d -split "`n")[0])
    $l = [Runner]::LazyGo($blob, $offs['l_exprIsDefEqLazyBaT'], $Cases, $s)
    "lazy  seed=$s -> " + (($l -split "`n")[0])
    $l2 = [Runner]::Lazy2Go($blob, $offs['l_exprIsDefEqLazy2BaT'], $Cases, $s)
    "lazy2 seed=$s -> " + (($l2 -split "`n")[0])
  }
} finally { Pop-Location }