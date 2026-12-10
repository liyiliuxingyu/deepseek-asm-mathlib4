; beta.asm -- 受限 beta：app(lam t body) arg，body 只含 bvar 0、arg 闭合
        bits 64

%macro SET_OBASE 0
        mov     r11, [rel obaseOverride]
        test    r11, r11
        jnz     %%ob
        lea     r11, [rel betaOut]
%%ob:
        mov     [rel obase], r11
%endmacro
        section .bss
        align 16
betaOut: resb 65536
betaRootVal: resq 1
replacePtr: resq 1
replaceWith: resq 1
tblPtr: resq 1
argBase: resq 1
spineArgs: resq 64
spineN:  resq 8
iotaArgs: resq 64
recNparams: resq 1
recMajorIdx: resq 1
recRules: resq 1
ruleNfields: resq 1
ruleRhs: resq 1
fieldCnt: resq 1
obase:   resq 1
obaseOverride: resq 1
noCopy:  resq 1
dbgRing: resq 128
dbgRingN: resq 1
headNode: resq 1
deepHits: resq 1
deepEnter: resq 1
recLookups: resq 1
recFound: resq 1
ncBeta: resq 1
dbgF1: resq 1
dbgCallN: resq 1
cBetaHead: resq 1
logOn: resq 1
cCopyTotal: resq 1
dBrN: resq 1
dI0: resq 1
dI1: resq 1
dI2: resq 1
dI3: resq 1
dIPos: resq 1
dIArg: resq 1
dBrK: resq 1
dBrAcc: resq 1
dBrTag: resq 1
cPreCalls: resq 1
cBrCp: resq 1
cBrStrip: resq 1
cBrDone: resq 1
cBetaFallback: resq 1
dbgCallOff: resq 16
dbgCallTag: resq 16
dbgCallCB: resq 16
dbgF2: resq 1
dbgF3: resq 1
dbgF4: resq 1
ncProj: resq 1
iotaMiss2: resq 1
curBase: resq 1
substDepth: resq 1
liftAmt: resq 1
dArgN: resq 1
dArgDepth: resq 8
dArgOff: resq 8
dbgA: resq 1
dbgB: resq 1
dbgC: resq 1
dbgD: resq 1
spineWalk: resq 1
it1Base: resq 1
it1Root: resq 1
spineNoApp: resq 1
projNoTag: resq 1
projNoSpine: resq 1
projOob: resq 1
projOk: resq 1
pRootTag: resq 1
pStructTag: resq 1
pStructOff: resq 1
pRootOff: resq 1
defLenA: resq 1
defRootA: resq 1
dqbase: resq 1
lazyA: resb 32768
lazyB: resb 32768
lzTblAbs: resq 1
lzTblOrig: resq 1
lzCtorName: resq 1
lzNparams: resq 1
lzNfields: resq 1
lzNMotives: resq 1
brN: resq 1
brK: resq 1
brPtr: resq 1
brAcc: resq 1
brRes: resq 1
brBase: resq 1
lzNMinors: resq 1
        align 8
iotaFinal: resq 64
stepKind: resq 1
lzApprox: resq 1
dqA: resq 1
dqB: resq 1
defArena: resb 65536
dbgFirst: resq 1
stepCalls: resq 1
appPath: resq 1
replHits: resq 1
dbgRoot: resq 1
dbgHead: resq 1
dbgRepl: resq 1
dbgIbase: resq 1
bodyHits: resq 1
recHits:  resq 1
whnfTblAbs: resq 1
tblForce: resq 1
tblOrigBase: resq 1
whnfTblOrig: resq 1
whnfA:   resb 65560
whnfB:   resb 65560
whnfBase: resq 1
whnfLen: resq 1
whnfRoot: resq 1
argN:    resq 1
betaLen:  resq 1
ibase:   resq 1
subst:   resq 1

        section .text
        global l_exprBetaBa
        global l_exprBetaBaT
        global l_exprSubstBaT
        global l_exprIotaBaT
        global l_exprProjBa
        global l_exprProjBaT
        global l_exprStepBaT
        global l_exprWhnfBaT
        global l_whnfByte
        global l_whnfRoot
        global l_noCopyVal
        global l_bodyHitsVal
        global l_deepHitsVal
        global l_projStats
        global l_deepEnterV
        global l_pRootTag
        global l_exprIsDefEqBaT
        global l_exprIsDefEqLazyBaT
        global l_exprIsDefEqLazy2BaT
        global l_recLookups
        global l_recFound
        global l_pStructTag
        global l_pStructOff
        global l_pRootOff
        global l_projNoTag
        global l_projNoSpine
        global l_projOob
        global l_deepEnterVal
        global l_spineWalkVal
        global l_it1Base
        global l_it1Root
        global l_spineNoAppVal
        global l_stepCallsVal
        global l_dbgVals
        global l_dbgRootRaw
        global l_dbgHeadV
        global l_dbgHeadAbs
        global l_dbgCopy
        global l_dbgBaseAbs
        global l_replHitsVal
        global l_recHitsVal
        global l_betaByte
        global l_hasGE1
        global l_hasBvar
        global l_copyAt
        global l_outPtr
        global l_betaRoot

; ---------------------------------------------------------------- emit
; rax=tag rdx=a rcx=b r8=c ; 返回 rax=节点偏移
emit4:
        push    r9
        mov     r9, [rel betaLen]
        mov     r10, [rel obase]
        add     r10, r9
        mov     [r10], rax
        mov     [r10+8], rdx
        mov     [r10+16], rcx
        mov     [r10+24], r8
        add     r9, 32
        mov     [rel betaLen], r9
        sub     r9, 32
        mov     rax, r9
        pop     r9
        ret

; ---------------------------------------------------------------- hasBvarGE1
; rcx = node -> eax
hasGE1:
        push    rbx
        mov     rbx, rcx
        mov     rax, [rbx]
        cmp     rax, 1
        jne     .recurse
        mov     rax, [rbx+8]
        cmp     rax, 1
        jae     .yes
        jmp     .no
.recurse:
        ; 遍历孩子
        cmp     rax, 5
        je      .two
        cmp     rax, 6
        je      .two
        cmp     rax, 7
        je      .two
        cmp     rax, 8
        je      .three
        cmp     rax, 10
        je      .one
        cmp     rax, 11
        je      .oneC
        cmp     rax, 4
        je      .oneL
        cmp     rax, 21
        je      .one
        cmp     rax, 22
        je      .two
        cmp     rax, 23
        je      .two
        cmp     rax, 30
        je      .two
        jmp     .no
.oneC:
        mov     rcx, [rbx+24]
        add     rcx, [rel ibase]
        call    hasGE1
        jmp     .out
.oneL:
        mov     rcx, [rbx+16]
        add     rcx, [rel ibase]
        call    hasGE1
        jmp     .out
.one:
        mov     rcx, [rbx+8]
        add     rcx, [rel ibase]
        call    hasGE1
        jmp     .out
.two:
        mov     rcx, [rbx+8]
        add     rcx, [rel ibase]
        call    hasGE1
        test    eax, eax
        jnz     .yes
        mov     rcx, [rbx+16]
        add     rcx, [rel ibase]
        call    hasGE1
        jmp     .out
.three:
        mov     rcx, [rbx+8]
        add     rcx, [rel ibase]
        call    hasGE1
        test    eax, eax
        jnz     .yes
        mov     rcx, [rbx+16]
        add     rcx, [rel ibase]
        call    hasGE1
        test    eax, eax
        jnz     .yes
        mov     rcx, [rbx+24]
        add     rcx, [rel ibase]
        call    hasGE1
        jmp     .out
.yes:
        mov     eax, 1
        jmp     .out
.no:
        xor     eax, eax
.out:
        pop     rbx
        ret

; ---------------------------------------------------------------- hasBvar
; rcx = node -> eax（任意 bvar）
hasBvar:
        push    rbx
        mov     rbx, rcx
        mov     rax, [rbx]
        cmp     rax, 1
        jne     .recurse
        mov     eax, 1
        jmp     .out
.recurse:
        cmp     rax, 5
        je      .two
        cmp     rax, 6
        je      .two
        cmp     rax, 7
        je      .two
        cmp     rax, 8
        je      .three
        cmp     rax, 10
        je      .one
        cmp     rax, 11
        je      .oneC
        cmp     rax, 4
        je      .oneL
        cmp     rax, 21
        je      .one
        cmp     rax, 22
        je      .two
        cmp     rax, 23
        je      .two
        cmp     rax, 30
        je      .two
        jmp     .no
.oneC:
        mov     rcx, [rbx+24]
        add     rcx, [rel ibase]
        call    hasBvar
        jmp     .out
.oneL:
        mov     rcx, [rbx+16]
        add     rcx, [rel ibase]
        call    hasBvar
        jmp     .out
.one:
        mov     rcx, [rbx+8]
        add     rcx, [rel ibase]
        call    hasBvar
        jmp     .out
.two:
        mov     rcx, [rbx+8]
        add     rcx, [rel ibase]
        call    hasBvar
        test    eax, eax
        jnz     .yes
        mov     rcx, [rbx+16]
        add     rcx, [rel ibase]
        call    hasBvar
        jmp     .out
.three:
        mov     rcx, [rbx+8]
        add     rcx, [rel ibase]
        call    hasBvar
        test    eax, eax
        jnz     .yes
        mov     rcx, [rbx+16]
        add     rcx, [rel ibase]
        call    hasBvar
        test    eax, eax
        jnz     .yes
        mov     rcx, [rbx+24]
        add     rcx, [rel ibase]
        call    hasBvar
        jmp     .out
.yes:
        mov     eax, 1
        jmp     .out
.no:
        xor     eax, eax
.out:
        pop     rbx
        ret

; ---------------------------------------------------------------- copyNode
; rcx = 输入节点指针 -> rax = 新 offset, rdx = 新 out 尾
copyNode:
        inc     qword [rel cCopyTotal]
        mov     rax, [rel dbgCallN]
        cmp     qword [rel logOn], 0
        je      .no_call_log
        cmp     rax, 16
        jae     .no_call_log
        mov     r11, rcx
        sub     r11, [rel ibase]
        lea     r10, [rel dbgCallOff]
        mov     [r10 + rax*8], r11
        mov     r11, [rcx]
        lea     r10, [rel dbgCallTag]
        mov     [r10 + rax*8], r11
        mov     r11, [rel curBase]
        lea     r10, [rel dbgCallCB]
        mov     [r10 + rax*8], r11
        inc     qword [rel dbgCallN]
.no_call_log:
        push    rbx
        push    r12
        push    r13
        push    r14
        push    r15
        sub     rsp, 8
        mov     rbx, rcx
        cmp     rbx, [rel replacePtr]
        jne     .norepl
        inc     qword [rel replHits]
        mov     rcx, [rel replaceWith]
        mov     qword [rel replacePtr], 0
        ; replaceWith 是表里的 body：子节点偏移相对 tblOrigBase（0 时退回 ibase）
        mov     rax, [rel curBase]
        push    rax
        mov     rax, [rel tblOrigBase]
        test    rax, rax
        jnz     .rpl_have
        mov     rax, [rel ibase]
.rpl_have:
        mov     [rel curBase], rax
        call    copyNode
        pop     rcx
        mov     [rel curBase], rcx
        jmp     .fin
.norepl:
        mov     rax, [rbx]
        cmp     rax, 1
        je      .bvar
        cmp     rax, 5
        je      .two
        cmp     rax, 6
        je      .binder
        cmp     rax, 7
        je      .binder
        cmp     rax, 8
        je      .three
        cmp     rax, 10
        je      .oneA
        cmp     rax, 11
        je      .proj
        cmp     rax, 4
        je      .const
        cmp     rax, 21
        je      .oneA
        cmp     rax, 22
        je      .two
        cmp     rax, 23
        je      .two
        cmp     rax, 30
        je      .two
        ; 叶子：2,3,9,20,24,25,31 等
        mov     rax, [rbx]
        test    rax, rax
        jnz     .leaf_ok
        mov     [rel dbgD], rbx
        mov     rax, [rel ibase]
        mov     [rel dbgB], rax
        mov     rax, [rbx]
.leaf_ok:
        mov     rdx, [rbx+8]
        mov     rcx, [rbx+16]
        mov     r8, [rbx+24]
        call    emit4
        jmp     .fin
.bvar:
        mov     rax, [rbx+8]
        mov     r9, [rel subst]
        test    r9, r9
        jz      .bvar_args
        mov     r10, [rel substDepth]
        cmp     rax, r10
        je      .bvar_hit
        ja      .bvar_dec
        ; idx < depth：保持不变
        mov     rdx, rax
        mov     rax, 1
        xor     ecx, ecx
        xor     r8d, r8d
        call    emit4
        jmp     .fin
.bvar_hit:
        mov     rcx, r9
        mov     rax, [rel subst]
        mov     qword [rel subst], 0
        push    rax
        ; 实参拷贝：depth 归零、lift=d
        mov     rax, [rel substDepth]
        mov     [rel liftAmt], rax
        push    rax
        mov     qword [rel substDepth], 0
        ; 记录：实参拷贝时的 depth 与偏移（前 8 次）
        mov     rax, [rel dArgN]
        cmp     rax, 8
        jae     .nolog_arg
        mov     r11, [rel substDepth]
        lea     r10, [rel dArgDepth]
        mov     [r10 + rax*8], r11
        mov     r11, rcx
        sub     r11, [rel ibase]
        lea     r10, [rel dArgOff]
        mov     [r10 + rax*8], r11
        inc     qword [rel dArgN]
.nolog_arg:
        mov     r9, [rel curBase]
        push    r9
        mov     r9, [rel ibase]
        mov     [rel curBase], r9
        call    copyNode
        pop     r9
        mov     [rel curBase], r9
        pop     rdx
        mov     [rel substDepth], rdx
        mov     qword [rel liftAmt], 0
        mov     rdx, rax
        pop     rax
        mov     [rel subst], rax
        mov     rax, rdx
        jmp     .fin
.bvar_args:
        mov     [rel dbgA], rax
        mov     rax, [rel argBase]
        mov     [rel dbgB], rax
        mov     rax, [rel ibase]
        mov     [rel dbgC], rax
        mov     rax, [rel dbgA]
        mov     r11, [rel substDepth]
        test    r11, r11
        jz      .bvar_args_go
        cmp     rax, r11
        jb      .bvar_emit
        sub     rax, r11
.bvar_args_go:
        mov     r10, [rel argN]
        test    r10, r10
        jz      .bvar_emit
        cmp     rax, r10
        jae     .bvar_shift
        mov     rcx, [rel argBase]
        mov     rcx, [rcx+rax*8]
        add     rcx, [rel ibase]
        push    r10
        mov     r10, [rel curBase]
        push    r10
        mov     r10, [rel ibase]
        mov     [rel curBase], r10
        mov     qword [rel argN], 0
        call    copyNode
        pop     r10
        mov     [rel curBase], r10
        pop     r10
        mov     [rel argN], r10
        jmp     .fin
.bvar_shift:
        sub     rax, r10
        mov     rdx, rax
        mov     rax, 1
        xor     ecx, ecx
        xor     r8d, r8d
        call    emit4
        jmp     .fin
.bvar_dec:
        dec     rax
        mov     rdx, rax
        mov     rax, 1
        xor     ecx, ecx
        xor     r8d, r8d
        call    emit4
        jmp     .fin
.bvar_emit:
        mov     rdx, [rbx+8]
        mov     r11, [rel substDepth]
        cmp     rdx, r11
        jb      .bvar_emit2
        add     rdx, [rel liftAmt]
.bvar_emit2:
        mov     rax, 1
        xor     ecx, ecx
        xor     r8d, r8d
        call    emit4
        jmp     .fin
.oneA:
        mov     rcx, [rbx+8]
        add     rcx, [rel curBase]
        call    copyNode
        mov     r12, rax                ; 子偏移
        mov     rax, [rbx]
        mov     rdx, r12
        xor     ecx, ecx
        xor     r8d, r8d
        call    emit4
        jmp     .fin
.proj:
        mov     rcx, [rbx+24]
        add     rcx, [rel curBase]
        call    copyNode
        mov     r12, rax
        mov     rax, [rbx]
        mov     rdx, [rbx+8]
        mov     rcx, [rbx+16]
        mov     r8, r12
        call    emit4
        jmp     .fin
.const:
        mov     rcx, [rbx+16]
        add     rcx, [rel curBase]
        call    copyNode
        mov     r12, rax
        mov     rax, 4
        mov     rdx, [rbx+8]
        mov     rcx, r12
        xor     r8d, r8d
        call    emit4
        jmp     .fin
.two:
        mov     rcx, [rbx+8]
        add     rcx, [rel curBase]
        call    copyNode
        mov     r12, rax
        mov     rcx, [rbx+16]
        add     rcx, [rel curBase]
        call    copyNode
        mov     r13, rax
        mov     rax, [rbx]
        mov     rdx, r12
        mov     rcx, r13
        xor     r8d, r8d
        call    emit4
        jmp     .fin
.binder:
        mov     rcx, [rbx+8]
        add     rcx, [rel curBase]
        call    copyNode
        mov     r12, rax
        inc     qword [rel substDepth]
        mov     rcx, [rbx+16]
        add     rcx, [rel curBase]
        call    copyNode
        dec     qword [rel substDepth]
        mov     r13, rax
        mov     rax, [rbx]
        mov     rdx, r12
        mov     rcx, r13
        mov     r8, [rbx+24]
        call    emit4
        jmp     .fin
.three:
        mov     rcx, [rbx+8]
        add     rcx, [rel curBase]
        call    copyNode
        mov     r12, rax
        mov     rcx, [rbx+16]
        add     rcx, [rel curBase]
        call    copyNode
        mov     r13, rax
        inc     qword [rel substDepth]
        mov     rcx, [rbx+24]
        add     rcx, [rel curBase]
        call    copyNode
        dec     qword [rel substDepth]
        mov     r14, rax
        mov     rax, [rbx]
        mov     rdx, r12
        mov     rcx, r13
        mov     r8, r14
        call    emit4
        jmp     .fin
.fin:
        mov     rdx, [rel betaLen]
        add     rsp, 8
        pop     r15
        pop     r14
        pop     r13
        pop     r12
        pop     rbx
        ret

; ---------------------------------------------------------------- l_exprSubstBaT
; rcx = ba, rdx = off, r8 = argsOff, r9 = nargs
l_exprSubstBaT:
        push    rbx
        push    r12
        push    r13
        push    r14
        lea     rax, [rcx+24]
        mov     [rel ibase], rax
        mov     [rel curBase], rax
        mov     r14, rax
        mov     qword [rel betaLen], 0
        SET_OBASE
        mov     qword [rel subst], 0
        mov     qword [rel replacePtr], 0
        mov     qword [rel replaceWith], 0
        mov     qword [rel tblPtr], 0
        mov     rbx, r8
        shr     rbx, 1
        add     rbx, r14
        mov     [rel argBase], rbx
        mov     rbx, r9
        shr     rbx, 1
        mov     [rel argN], rbx
        mov     rcx, rdx
        shr     rcx, 1
        add     rcx, r14
        call    copyNode
        mov     [rel betaRootVal], rax
        mov     rax, [rel betaLen]
        lea     rax, [rax*2+1]
        pop     r14
        pop     r13
        pop     r12
        pop     rbx
        ret

; ---------------------------------------------------------------- findBody
; rcx = name id -> rax = body offset（-1 表示没有）
findBody:
        push    rbx
        mov     rbx, [rel tblPtr]
        cmp     qword [rbx], 60
        jne     .hdr_done
        mov     rbx, [rbx+8]
        add     rbx, [rel tblOrigBase]
.hdr_done:
.loop:
        test    rbx, rbx
        jz      .miss
        cmp     qword [rbx], 40
        jne     .miss
        cmp     qword [rbx+8], rcx
        je      .hit
        mov     rbx, [rbx+24]
        add     rbx, [rel tblOrigBase]
        jmp     .loop
.hit:
        inc     qword [rel bodyHits]
        mov     rax, [rbx+16]
        add     rax, [rel tblOrigBase]
        jmp     .out
.miss:
        mov     rax, -1
.out:
        pop     rbx
        ret

; ---------------------------------------------------------------- spine
; rcx = node -> rax = head const name（-1 不是 const），args 逆序（最外层在前）存 spineArgs
spine:
        push    rbx
        mov     rbx, rcx
        xor     r8, r8
.s_loop:
        cmp     qword [rbx], 5
        jne     .s_head
        inc     qword [rel spineWalk]
        mov     rax, [rbx+16]
        lea     r10, [rel spineArgs]
        mov     [r10 + r8*8], rax
        inc     r8
        mov     rbx, [rbx+8]
        add     rbx, [rel ibase]
        jmp     .s_loop
.s_head:
        inc     qword [rel spineNoApp]
        mov     [rel headNode], rbx
        mov     [rel spineN], r8
        cmp     qword [rbx], 4
        jne     .s_no
        mov     rax, [rbx+8]
        jmp     .s_out
.s_no:
        mov     rax, -1
.s_out:
        pop     rbx
        ret

; ---------------------------------------------------------------- findCtor
; rcx = name -> rax = nparams（-1 表示没有）
findCtor:
        push    rbx
        mov     rbx, [rel tblPtr]
        cmp     qword [rbx], 60
        jne     .hdr_done
        mov     rbx, [rbx+16]
        add     rbx, [rel tblOrigBase]
.hdr_done:
.loop:
        test    rbx, rbx
        jz      .miss
        cmp     qword [rbx], 52
        jne     .miss
        cmp     qword [rbx+8], rcx
        je      .hit
        mov     rbx, [rbx+24]
        add     rbx, [rel tblOrigBase]
        jmp     .loop
.hit:
        mov     rax, [rbx+16]
        jmp     .out
.miss:
        mov     rax, -1
.out:
        pop     rbx
        ret


; ---------------------------------------------------------------- is_def_eq_core（whnf 全归约后结构比较）
; rcx = ba, rdx = offA(boxed), r8 = offB(boxed), r9 = tbl(boxed) -> boxed 1/0
l_exprIsDefEqBaT:
        push    rbx
        push    r12
        push    r13
        push    r14
        push    r15
        sub     rsp, 8
        mov     rbx, rcx
        mov     r12, rdx
        mov     r13, r8
        mov     r14, r9
        ; ---- A 侧 ----
        mov     rcx, rbx
        mov     rdx, r12
        mov     r8,  r14
        mov     r9,  321                ; fuel 160
        call    l_exprWhnfBaT
        mov     rax, [rel whnfLen]
        mov     [rel defLenA], rax
        mov     rax, [rel whnfRoot]
        mov     [rel defRootA], rax
        mov     rcx, [rel whnfLen]
        mov     rsi, [rel whnfBase]
        lea     rdi, [rel defArena]
        rep     movsb
        ; ---- B 侧 ----
        mov     rcx, rbx
        mov     rdx, r13
        mov     r8,  r14
        mov     r9,  321
        call    l_exprWhnfBaT
        mov     rax, [rel whnfLen]
        mov     rsi, [rel whnfBase]
        lea     rdi, [rel defArena]
        add     rdi, [rel defLenA]
        mov     rcx, [rel whnfLen]
        rep     movsb
        ; ---- 比较 ----
        lea     rax, [rel defArena]
        mov     [rel dqbase], rax
        mov     [rel dqA], rax
        mov     rcx, [rel defLenA]
        add     rcx, rax
        mov     [rel dqB], rcx
        mov     rcx, [rel defRootA]
        add     rcx, [rel dqA]
        mov     rdx, [rel whnfRoot]
        add     rdx, [rel dqB]
        call    defCmp
        shl     rax, 1
        or      rax, 1
        add     rsp, 8
        pop     r15
        pop     r14
        pop     r13
        pop     r12
        pop     rbx
        ret

; rcx = a（基址 dqA）, rdx = b（基址 dqB）-> rax = 1/0（level 结构相等）
lvlCmp:
        push    rbx
        push    r12
        mov     rbx, rcx
        mov     r12, rdx
        mov     rax, [rbx]
        cmp     rax, [r12]
        jne     .no
        cmp     rax, 21
        je      .one
        cmp     rax, 22
        je      .two
        cmp     rax, 23
        je      .two
        cmp     rax, 30
        je      .two
        mov     rax, [rbx+8]
        cmp     rax, [r12+8]
        jne     .no
        mov     eax, 1
        jmp     .out
.one:
        mov     rcx, [rbx+8]
        add     rcx, [rel dqA]
        mov     rdx, [r12+8]
        add     rdx, [rel dqB]
        call    lvlCmp
        jmp     .out
.two:
        mov     rcx, [rbx+8]
        add     rcx, [rel dqA]
        mov     rdx, [r12+8]
        add     rdx, [rel dqB]
        call    lvlCmp
        test    eax, eax
        jz      .no
        mov     rcx, [rbx+16]
        add     rcx, [rel dqA]
        mov     rdx, [r12+16]
        add     rdx, [rel dqB]
        call    lvlCmp
        jmp     .out
.no:
        xor     eax, eax
.out:
        pop     r12
        pop     rbx
        ret

; rcx = a 指针, rdx = b 指针（同一基址 dqbase）-> rax = 1/0
defCmp:
        push    rbx
        push    r12
        mov     rbx, rcx
        mov     r12, rdx
        mov     rax, [rbx]
        cmp     rax, [r12]
        jne     .no
        cmp     rax, 4
        je      .const
        cmp     rax, 5
        je      .two
        cmp     rax, 6
        je      .three
        cmp     rax, 7
        je      .three
        cmp     rax, 8
        je      .three
        cmp     rax, 11
        je      .proj
        cmp     rax, 10
        je      .sort
        ; 叶子（1/2/3/9/20..）
        mov     rax, [rbx+8]
        cmp     rax, [r12+8]
        jne     .no
        mov     eax, 1
        jmp     .out
.const:
        mov     rax, [rbx+8]
        cmp     rax, [r12+8]
        jne     .no
        mov     rcx, [rbx+16]
        add     rcx, [rel dqA]
        mov     rdx, [r12+16]
        add     rdx, [rel dqB]
        call    lvlCmp
        jmp     .out
.sort:
        mov     rcx, [rbx+8]
        add     rcx, [rel dqA]
        mov     rdx, [r12+8]
        add     rdx, [rel dqB]
        call    lvlCmp
        jmp     .out
.two:
        mov     rcx, [rbx+8]
        add     rcx, [rel dqA]
        mov     rdx, [r12+8]
        add     rdx, [rel dqB]
        call    defCmp
        test    eax, eax
        jz      .no
        mov     rcx, [rbx+16]
        add     rcx, [rel dqA]
        mov     rdx, [r12+16]
        add     rdx, [rel dqB]
        call    defCmp
        jmp     .out
.three:
        cmp     qword [rbx], 8
        je      .let3
        mov     rax, [rbx+24]
        cmp     rax, [r12+24]
        jne     .no
        mov     rcx, [rbx+8]
        add     rcx, [rel dqA]
        mov     rdx, [r12+8]
        add     rdx, [rel dqB]
        call    defCmp
        test    eax, eax
        jz      .no
        mov     rcx, [rbx+16]
        add     rcx, [rel dqA]
        mov     rdx, [r12+16]
        add     rdx, [rel dqB]
        call    defCmp
        jmp     .out
.let3:
        mov     rcx, [rbx+8]
        add     rcx, [rel dqA]
        mov     rdx, [r12+8]
        add     rdx, [rel dqB]
        call    defCmp
        test    eax, eax
        jz      .no
        mov     rcx, [rbx+16]
        add     rcx, [rel dqA]
        mov     rdx, [r12+16]
        add     rdx, [rel dqB]
        call    defCmp
        test    eax, eax
        jz      .no
        mov     rcx, [rbx+24]
        add     rcx, [rel dqA]
        mov     rdx, [r12+24]
        add     rdx, [rel dqB]
        call    defCmp
        jmp     .out
.proj:
        mov     rax, [rbx+16]
        cmp     rax, [r12+16]
        jne     .no
        mov     rcx, [rbx+24]
        add     rcx, [rel dqA]
        mov     rdx, [r12+24]
        add     rdx, [rel dqB]
        call    defCmp
        jmp     .out
.no:
        xor     eax, eax
.out:
        pop     r12
        pop     rbx
        ret


; ---------------------------------------------------------------- 惰性 is_def_eq_core
; 先结构比较；失配才两侧各 step 一步；带深度上限
; rcx = ba, rdx = offA(boxed), r8 = offB(boxed), r9 = tbl(boxed) -> boxed 1/0
l_exprIsDefEqLazyBaT:
        push    rbx
        push    r12
        push    r13
        push    r14
        push    r15
        sub     rsp, 8
        mov     rbx, rcx
        mov     r12, rdx
        mov     r13, r8
        mov     r14, r9
        mov     r15, 8                  ; 深度
        lea     rax, [rbx+24]
        mov     [rel dqA], rax
        mov     [rel dqB], rax
        mov     [rel lzTblOrig], rax
        mov     rax, r14
        shr     rax, 1
        add     rax, [rel lzTblOrig]
        mov     [rel lzTblAbs], rax
.lz_loop:
        mov     rcx, r12
        shr     rcx, 1
        add     rcx, [rel dqA]
        mov     rdx, r13
        shr     rdx, 1
        add     rdx, [rel dqB]
        call    defCmp
        test    eax, eax
        jnz     .lz_true
        test    r15, r15
        jz      .lz_false
        dec     r15
        mov     qword [rsp], 0
        ; ---- A 侧 whnf 一步（输入基址 = dqA，表用绝对地址强制）----
        mov     rax, [rel lzTblAbs]
        mov     [rel tblForce], rax
        mov     rax, [rel lzTblOrig]
        mov     [rel tblOrigBase], rax
        mov     rcx, [rel dqA]
        sub     rcx, 24
        mov     rdx, r12
        xor     r8d, r8d
        mov     r9, 3
        call    l_exprWhnfBaT
        cmp     qword [rel noCopy], 0
        jne     .lz_a_done
        mov     rcx, [rel whnfLen]
        mov     rsi, [rel whnfBase]
        lea     rdi, [rel lazyA]
        rep     movsb
        lea     rax, [rel lazyA]
        mov     [rel dqA], rax
        mov     rax, [rel whnfRoot]
        shl     rax, 1
        or      rax, 1
        mov     r12, rax
        mov     qword [rsp], 1
.lz_a_done:
        ; ---- B 侧 whnf 一步（输入基址 = dqB，表用绝对地址强制）----
        mov     rax, [rel lzTblAbs]
        mov     [rel tblForce], rax
        mov     rax, [rel lzTblOrig]
        mov     [rel tblOrigBase], rax
        mov     rcx, [rel dqB]
        sub     rcx, 24
        mov     rdx, r13
        xor     r8d, r8d
        mov     r9, 3
        call    l_exprWhnfBaT
        cmp     qword [rel noCopy], 0
        jne     .lz_b_done
        mov     rcx, [rel whnfLen]
        mov     rsi, [rel whnfBase]
        lea     rdi, [rel lazyB]
        rep     movsb
        lea     rax, [rel lazyB]
        mov     [rel dqB], rax
        mov     rax, [rel whnfRoot]
        shl     rax, 1
        or      rax, 1
        mov     r13, rax
        mov     qword [rsp], 1
.lz_b_done:
        cmp     qword [rsp], 0
        jne     .lz_loop
.lz_false:
        xor     eax, eax
        shl     rax, 1
        or      rax, 1
        jmp     .lz_out
.lz_true:
        mov     rax, 3
.lz_out:
        mov     qword [rel tblForce], 0
        add     rsp, 8
        pop     r15
        pop     r14
        pop     r13
        pop     r12
        pop     rbx
        ret


; ---------------------------------------------------------------- 惰性 is_def_eq v2（单侧按需 + approx）
; rcx = ba, rdx = offA(boxed), r8 = offB(boxed), r9 = tbl(boxed) -> boxed 1/0
l_exprIsDefEqLazy2BaT:
        push    rbx
        push    r12
        push    r13
        push    r14
        push    r15
        sub     rsp, 8
        mov     rbx, rcx
        mov     r12, rdx
        mov     r13, r8
        mov     r14, r9
        mov     r15, 8                  ; depth
        mov     qword [rel lzApprox], 16 ; delta 预算
        lea     rax, [rbx+24]
        mov     [rel dqA], rax
        mov     [rel dqB], rax
        mov     [rel lzTblOrig], rax
        mov     rax, r14
        shr     rax, 1
        add     rax, [rel lzTblOrig]
        mov     [rel lzTblAbs], rax
.lz2_loop:
        mov     rcx, r12
        shr     rcx, 1
        add     rcx, [rel dqA]
        mov     rdx, r13
        shr     rdx, 1
        add     rdx, [rel dqB]
        call    defCmp
        test    eax, eax
        jnz     .lz2_true
        test    r15, r15
        jz      .lz2_false
        dec     r15
        ; ---- 只试 A 侧 ----
        mov     rax, [rel lzTblAbs]
        mov     [rel tblForce], rax
        mov     rax, [rel lzTblOrig]
        mov     [rel tblOrigBase], rax
        mov     rcx, [rel dqA]
        sub     rcx, 24
        mov     rdx, r12
        xor     r8d, r8d
        mov     r9, 3
        call    l_exprWhnfBaT
        cmp     qword [rel noCopy], 0
        jne     .lz2_try_b
        cmp     qword [rel stepKind], 1
        jne     .lz2_a_ok
        cmp     qword [rel lzApprox], 0
        jle     .lz2_false
        dec     qword [rel lzApprox]
.lz2_a_ok:
        mov     rcx, [rel whnfLen]
        mov     rsi, [rel whnfBase]
        lea     rdi, [rel lazyA]
        rep     movsb
        lea     rax, [rel lazyA]
        mov     [rel dqA], rax
        mov     rax, [rel whnfRoot]
        shl     rax, 1
        or      rax, 1
        mov     r12, rax
        jmp     .lz2_loop
.lz2_try_b:
        ; ---- A 不动，试 B 侧 ----
        mov     rax, [rel lzTblAbs]
        mov     [rel tblForce], rax
        mov     rax, [rel lzTblOrig]
        mov     [rel tblOrigBase], rax
        mov     rcx, [rel dqB]
        sub     rcx, 24
        mov     rdx, r13
        xor     r8d, r8d
        mov     r9, 3
        call    l_exprWhnfBaT
        cmp     qword [rel noCopy], 0
        jne     .lz2_false
        cmp     qword [rel stepKind], 1
        jne     .lz2_b_ok
        cmp     qword [rel lzApprox], 0
        jle     .lz2_false
        dec     qword [rel lzApprox]
.lz2_b_ok:
        mov     rcx, [rel whnfLen]
        mov     rsi, [rel whnfBase]
        lea     rdi, [rel lazyB]
        rep     movsb
        lea     rax, [rel lazyB]
        mov     [rel dqB], rax
        mov     rax, [rel whnfRoot]
        shl     rax, 1
        or      rax, 1
        mov     r13, rax
        jmp     .lz2_loop
.lz2_false:
        mov     rax, 1
        jmp     .lz2_out
.lz2_true:
        mov     rax, 3
.lz2_out:
        mov     qword [rel tblForce], 0
        add     rsp, 8
        pop     r15
        pop     r14
        pop     r13
        pop     r12
        pop     rbx
        ret

; ---------------------------------------------------------------- findRecPtr
; rcx = rec 名 -> rax = rec 节点指针（0 表示没有）
findRecPtr:
        push    rbx
        mov     rbx, [rel tblPtr]
        cmp     qword [rbx], 60
        jne     .frp_loop
        mov     rbx, [rbx+24]
        add     rbx, [rel tblOrigBase]
.frp_loop:
        test    rbx, rbx
        jz      .frp_no
        cmp     qword [rbx], 50
        jne     .frp_no
        cmp     qword [rbx+8], rcx
        je      .frp_yes
        mov     rbx, [rbx+56]
        add     rbx, [rel tblOrigBase]
        jmp     .frp_loop
.frp_yes:
        mov     rax, rbx
        jmp     .frp_out
.frp_no:
        xor     eax, eax
.frp_out:
        pop     rbx
        ret

; ---------------------------------------------------------------- l_exprIotaBaT
; rcx = ba, rdx = off, r8 = table off -> boxed len；结果在 betaOut，根在 betaRootVal
l_exprIotaBaT:
        push    rbx
        push    r12
        push    r13
        push    r14
        push    r15
        sub     rsp, 8
        lea     rax, [rcx+24]
        mov     [rel ibase], rax
        mov     [rel curBase], rax
        mov     [rel curBase], rax
        mov     r14, rax
        mov     qword [rel betaLen], 0
        SET_OBASE
        mov     qword [rel subst], 0
        mov     qword [rel replacePtr], 0
        mov     qword [rel replaceWith], 0
        mov     qword [rel argN], 0
        mov     rax, [rel tblForce]
        test    rax, rax
        jz      .tbl_local
        mov     [rel tblPtr], rax
        jmp     .tbl_ok
.tbl_local:
        mov     rax, r8
        sar     rax, 1
        add     rax, r14
        mov     [rel tblPtr], rax
        mov     [rel tblOrigBase], r14
.tbl_ok:
        mov     r13, rdx
        shr     r13, 1
        add     r13, r14
        ; 展开 root 的 spine
        mov     rbx, r13
        xor     r12, r12
        lea     r11, [rel spineArgs]
.iro_walk:
        cmp     qword [rbx], 5
        jne     .iro_head
        mov     rax, [rbx+16]
        mov     [r11 + r12*8], rax
        inc     r12
        cmp     r12, 60
        jae     .iro_nocopy
        mov     rbx, [rbx+8]
        add     rbx, r14
        jmp     .iro_walk
.iro_head:
        inc     qword [rel spineNoApp]
        cmp     qword [rbx], 4
        jne     .iro_nocopy
        mov     rcx, [rbx+8]
        call    findRecPtr
        test    rax, rax
        jz      .iro_nocopy
        mov     r15, rax
        mov     rax, [r15+24]
        mov     [rel lzNMotives], rax
        mov     rax, [r15+32]
        mov     [rel lzNMinors], rax
        mov     rcx, [r15+40]
        cmp     rcx, r12
        jae     .iro_nocopy
        mov     rax, r12
        sub     rax, rcx
        dec     rax
        lea     r11, [rel spineArgs]
        mov     rcx, [r11 + rax*8]
        add     rcx, r14
        ; major spine
        mov     rbx, rcx
        xor     r10, r10
        lea     r9, [rel iotaArgs]
.iro_mwalk:
        cmp     qword [rbx], 5
        jne     .iro_mhead
        mov     rax, [rbx+16]
        mov     [r9 + r10*8], rax
        inc     r10
        cmp     r10, 60
        jae     .iro_nocopy
        mov     rbx, [rbx+8]
        add     rbx, r14
        jmp     .iro_mwalk
.iro_mhead:
        cmp     qword [rbx], 4
        jne     .iro_nocopy
        mov     r8, [rbx+8]
        mov     [rel lzCtorName], r8
        mov     rbx, [r15+48]
        add     rbx, [rel tblOrigBase]
.iro_rules:
        test    rbx, rbx
        jz      .iro_nocopy
        cmp     qword [rbx], 51
        jne     .iro_nocopy
        cmp     qword [rbx+8], r8
        je      .iro_rule
        mov     rbx, [rbx+32]
        add     rbx, [rel tblOrigBase]
        jmp     .iro_rules
.iro_rule:
        mov     qword [rel stepKind], 2
        mov     rax, [rbx+16]
        mov     [rel lzNfields], rax
        mov     rcx, [rel lzCtorName]
        call    findCtor
        cmp     rax, -1
        jne     .iro_have_np
        xor     eax, eax
.iro_have_np:
        mov     [rel lzNparams], rax
        add     rax, [rel lzNfields]
        cmp     rax, r10
        jne     .iro_nocopy
        ; root 实参数必须 >= nparams + nmotives + nminors + 1（major）
        mov     rax, [rel lzNparams]
        add     rax, [rel lzNMotives]
        add     rax, [rel lzNMinors]
        inc     rax
        cmp     rax, r12
        ja      .iro_nocopy
        mov     rax, [rbx+24]
        add     rax, [rel tblOrigBase]
        mov     [rel ruleRhs], rax
        mov     [rel dbgB], rax
        inc     qword [rel recHits]
        ; ---- 按 Lean 的规则 rhs 绑定顺序构造 iotaFinal ----
        ; [params, motives, minors, fields, major, extra]
        ; 先把 spineArgs 与 major 实参都反转为 first-to-last 顺序
        xor     rax, rax
        mov     rdx, r12
        dec     rdx
        lea     r11, [rel spineArgs]
.iro_rev_root:
        cmp     rax, rdx
        jae     .iro_rev_root_done
        mov     rcx, [r11 + rax*8]
        mov     rbx, [r11 + rdx*8]
        mov     [r11 + rax*8], rbx
        mov     [r11 + rdx*8], rcx
        inc     rax
        dec     rdx
        jmp     .iro_rev_root
.iro_rev_root_done:
        xor     rax, rax
        mov     rdx, r10
        test    rdx, rdx
        jz      .iro_rev_maj_done
        dec     rdx
        lea     r9, [rel iotaArgs]
.iro_rev_maj:
        cmp     rax, rdx
        jae     .iro_rev_maj_done
        mov     rcx, [r9 + rax*8]
        mov     rbx, [r9 + rdx*8]
        mov     [r9 + rax*8], rbx
        mov     [r9 + rdx*8], rcx
        inc     rax
        dec     rdx
        jmp     .iro_rev_maj
.iro_rev_maj_done:
        lea     r11, [rel spineArgs]
        lea     r9,  [rel iotaArgs]
        lea     r8,  [rel iotaFinal]
        xor     rdi, rdi                ; k
        ; params + motives + minors = spineArgs[0 .. nparams+nmotives+nminors)
        mov     rsi, [rel lzNparams]
        add     rsi, [rel lzNMotives]
        add     rsi, [rel lzNMinors]
        xor     rcx, rcx
.iro_cp_head:
        cmp     rcx, rsi
        jae     .iro_cp_head_done
        mov     rax, [r11 + rcx*8]
        mov     [r8 + rdi*8], rax
        inc     rdi
        inc     rcx
        jmp     .iro_cp_head
.iro_cp_head_done:
        ; fields = majorArgs[nparams .. r10)
        mov     rcx, [rel lzNparams]
.iro_cp_fields:
        cmp     rcx, r10
        jae     .iro_cp_fields_done
        mov     rax, [r9 + rcx*8]
        mov     [r8 + rdi*8], rax
        inc     rdi
        inc     rcx
        jmp     .iro_cp_fields
.iro_cp_fields_done:
        ; major
        mov     rcx, [r15+40]
        mov     rax, r12
        sub     rax, rcx
        dec     rax
        mov     rax, [r11 + rax*8]
        mov     [r8 + rdi*8], rax
        inc     rdi
        ; extra = spineArgs[majorIdx+1 .. r12)
        mov     rcx, [r15+40]
        inc     rcx
.iro_cp_extra:
        cmp     rcx, r12
        jae     .iro_cp_extra_done
        mov     rax, [r11 + rcx*8]
        mov     [r8 + rdi*8], rax
        inc     rdi
        inc     rcx
        jmp     .iro_cp_extra
.iro_cp_extra_done:
        mov     [rel argN], rdi
        mov     [rel dbgC], rdi
        mov     [rel brPtr], rdi
        mov     [rel dIArg], rdi
        lea     rax, [rel iotaFinal]
        mov     rax, [rax]
        mov     [rel dI0], rax
        lea     rax, [rel iotaFinal]
        mov     rax, [rax + 8]
        mov     [rel dI1], rax
        lea     rax, [rel iotaFinal]
        mov     rax, [rax + 16]
        mov     [rel dI2], rax
        lea     rax, [rel iotaFinal]
        mov     rax, [rax + 24]
        mov     [rel dI3], rax
        lea     rax, [rel iotaFinal]
        mov     [rel argBase], rax
        ; ---- kernel 风格：先拷 rhs（lambda 包裹），再依次拼 App（跳过 major）----
        mov     qword [rel betaLen], 0
        mov     qword [rel subst], 0
        mov     qword [rel argN], 0
        mov     rcx, [rel tblOrigBase]
        test    rcx, rcx
        jnz     .iro_base_ok
        mov     rcx, r14
.iro_base_ok:
        mov     [rel curBase], rcx
        mov     rcx, [rel ruleRhs]
        call    copyNode
        mov     [rel brAcc], rax
        mov     qword [rel brK], 0
        ; majorPos = nparams + nmotives + nminors + nfields
        mov     rax, [rel lzNparams]
        add     rax, [rel lzNMotives]
        add     rax, [rel lzNMinors]
        add     rax, [rel lzNfields]
        mov     [rel brN], rax
        mov     [rel dIPos], rax
.iro_apply_loop:
        mov     rax, [rel brK]
        cmp     rax, [rel brPtr]
        jae     .iro_apply_done
        cmp     rax, [rel brN]
        je      .iro_apply_next
        mov     [rel curBase], r14
        lea     r11, [rel iotaFinal]
        mov     rcx, [r11 + rax*8]
        add     rcx, r14
        call    copyNode
        mov     rcx, rax
        mov     rdx, [rel brAcc]
        mov     rax, 5
        xor     r8d, r8d
        call    emit4
        mov     [rel brAcc], rax
.iro_apply_next:
        inc     qword [rel brK]
        jmp     .iro_apply_loop
.iro_apply_done:
        mov     qword [rel stepKind], 2
        mov     rcx, [rel ibase]
        mov     [rel curBase], rcx
        mov     rax, [rel brAcc]
        jmp     .iro_done
.iro_nocopy:
        inc     qword [rel iotaMiss2]
        mov     qword [rel stepKind], 0
        mov     qword [rel noCopy], 1
        mov     rcx, r13
        call    copyNode
.iro_done:
        mov     rcx, [rel whnfBase]
        mov     [rel dbgA], rcx
        mov     rcx, [rel betaLen]
        mov     [rel dbgC], rcx
        mov     [rel betaRootVal], rax
        mov     rax, [rel betaLen]
        lea     rax, [rax*2+1]
        add     rsp, 8
        pop     r15
        pop     r14
        pop     r13
        pop     r12
        pop     rbx
        ret

; ---------------------------------------------------------------- l_exprProjBaT
; rcx = ba, rdx = off（无表）
l_exprProjBa:
        xor     r8d, r8d
        jmp     l_exprProjBaT

; rcx = ba, rdx = off, r8 = table off
l_exprProjBaT:
        push    rbx
        push    r12
        push    r13
        push    r14
        lea     rax, [rcx+24]
        mov     [rel ibase], rax
        mov     [rel curBase], rax
        mov     r14, rax
        mov     qword [rel betaLen], 0
        SET_OBASE
        mov     qword [rel subst], 0
        mov     qword [rel replacePtr], 0
        mov     qword [rel replaceWith], 0
        mov     qword [rel argN], 0
        mov     rax, [rel tblForce]
        test    rax, rax
        jz      .tbl_compute
        mov     [rel tblPtr], rax
        jmp     .tbl_ready
.tbl_compute:
        mov     rax, r8
        sar     rax, 1
        add     rax, r14
        mov     [rel tblPtr], rax
        mov     [rel tblOrigBase], r14
.tbl_ready:
        mov     r13, rdx
        shr     r13, 1
        add     r13, r14
        cmp     qword [r13], 11
        jne     .p_notag
        mov     r12, [r13+24]
        add     r12, r14
        mov     rcx, r12
        call    spine
        cmp     rax, -1
        je      .p_nospine
        mov     [rel ruleNfields], rax
        mov     rcx, rax
        call    findCtor
        cmp     rax, -1
        jne     .have_np
        xor     eax, eax
.have_np:
        mov     rbx, [rel spineN]
        mov     rdx, [r13+16]
        add     rdx, rax
        cmp     rdx, rbx
        jae     .p_oob
        mov     rcx, rbx
        sub     rcx, rdx
        dec     rcx
        lea     r10, [rel spineArgs]
        mov     rcx, [r10 + rcx*8]
        add     rcx, r14
        mov     qword [rel stepKind], 3
        call    copyNode
        inc     qword [rel projOk]
        jmp     .done
.p_notag:
        inc     qword [rel projNoTag]
        jmp     .nocopy
.p_nospine:
        inc     qword [rel projNoSpine]
        mov     rax, [r13]
        mov     [rel pRootTag], rax
        mov     rax, [r12]
        mov     [rel pStructTag], rax
        mov     rax, r12
        sub     rax, r14
        mov     [rel pStructOff], rax
        mov     rax, r13
        sub     rax, r14
        mov     [rel pRootOff], rax
        jmp     .nocopy
.p_oob:
        inc     qword [rel projOob]
        jmp     .nocopy
.nocopy:
        inc     qword [rel ncProj]
        mov     qword [rel stepKind], 0
        mov     qword [rel noCopy], 1
        mov     rcx, r13
        call    copyNode
.done:
        mov     [rel betaRootVal], rax
        mov     rax, [rel betaLen]
        lea     rax, [rax*2+1]
        pop     r14
        pop     r13
        pop     r12
        pop     rbx
        ret

; ---------------------------------------------------------------- findNatOp
; rcx = name -> rax = opcode（50..64）或 -1
findNatOp:
        push    rbx
        mov     rbx, [rel tblPtr]
        cmp     qword [rbx], 60
        jne     .none
        mov     rax, [rbx+32]
        test    rax, rax
        jz      .none
        test    rax, 7
        jnz     .none
        mov     rdx, rbx
        sub     rdx, [rel tblOrigBase]
        cmp     rax, rdx
        jae     .none
        mov     rbx, rax
        add     rbx, [rel tblOrigBase]
.loop:
        cmp     qword [rbx], 65
        jne     .none
        cmp     qword [rbx+16], rcx
        je      .hit
        mov     rax, [rbx+24]
        test    rax, rax
        jz      .none
        mov     rbx, rax
        add     rbx, [rel tblOrigBase]
        jmp     .loop
.hit:
        mov     rax, [rbx+8]
        jmp     .out
.none:
        mov     rax, -1
.out:
        pop     rbx
        ret

; ---------------------------------------------------------------- findRec
; rcx = name -> rax = 1/0
findRec:
        inc     qword [rel recLookups]
        mov     [rel pStructTag], rcx
        push    rbx
        mov     rbx, [rel tblPtr]
        cmp     qword [rbx], 60
        jne     .hdr_done
        mov     rbx, [rbx+24]
        add     rbx, [rel tblOrigBase]
.hdr_done:
.loop:
        test    rbx, rbx
        jz      .no
        cmp     qword [rbx], 50
        jne     .no
        cmp     qword [rbx+8], rcx
        je      .yes
        mov     rbx, [rbx+56]
        add     rbx, [rel tblOrigBase]
        jmp     .loop
.yes:
        mov     rax, 1
        jmp     .out
.no:
        xor     eax, eax
.out:
        pop     rbx
        ret

; ---------------------------------------------------------------- headName
; rcx = root ptr -> rax = head const name（-1 表示不是 const 头）
headName:
        call    spine
        ret

; ---------------------------------------------------------------- l_exprStepBaT
; rcx = ba, rdx = off, r8 = table off -> 单步归约（proj / iota / beta+zeta+delta）
l_exprStepBaT:
        inc     qword [rel stepCalls]
        cmp     qword [rel stepCalls], 2
        jne     .no_dbg2
        mov     [rel pRootOff], rcx
.no_dbg2:
        mov     qword [rel noCopy], 0
        mov     qword [rel betaLen], 0
        mov     qword [rel argN], 0
        mov     qword [rel subst], 0
        mov     qword [rel substDepth], 0
        mov     qword [rel dArgN], 0
        mov     qword [rel dbgCallN], 0
        mov     qword [rel cBetaHead], 0
        mov     qword [rel cBrCp], 0
        mov     qword [rel cBrStrip], 0
        mov     qword [rel cBrDone], 0
        mov     qword [rel cBetaFallback], 0
        mov     qword [rel logOn], 0
        mov     qword [rel cCopyTotal], 0
        push    rbx
        push    r12
        push    r13
        push    r14
        push    r15
        lea     rax, [rcx+24]
        mov     [rel ibase], rax
        mov     [rel curBase], rax
        mov     r14, rax
        cmp     qword [rel stepCalls], 2
        jne     .no_dbg2b
        mov     [rel pRootTag], r14
.no_dbg2b:
        mov     rax, [rel tblForce]
        test    rax, rax
        jz      .tbl_compute
        mov     [rel tblPtr], rax
        jmp     .tbl_ready
.tbl_compute:
        mov     rax, r8
        sar     rax, 1
        add     rax, r14
        mov     [rel tblPtr], rax
        mov     [rel tblOrigBase], r14
.tbl_ready:
        mov     r13, rdx
        shr     r13, 1
        add     r13, r14
        cmp     qword [rel stepCalls], 2
        jne     .no_dbg_root
        mov     rax, [r13]
        mov     [rel dbgRoot], rax
        mov     [rel dbgHead], r13
        mov     [rel dbgIbase], r14
.no_dbg_root:
        cmp     qword [r13], 11
        je      .proj
        mov     rcx, r13
        call    spine
        cmp     rax, -1
        je      .beta_head
        mov     rcx, rax
        call    findRec
        test    rax, rax
        jnz     .iota
        ; ---- Nat 内建归约（对应 Lean 的 reduceNat?；core 之后、delta 之前）----
        cmp     qword [r13], 5
        jne     .no_nat
        mov     rax, [r13+8]
        add     rax, r14
        cmp     qword [rax], 4
        jne     .nat_bin
        mov     rbx, [rax+8]
        mov     rcx, rbx
        call    findNatOp
        cmp     rax, -1
        jne     .nat_succ_chk
        mov     rax, rbx
.nat_succ_chk:
        cmp     rax, 50
        jne     .no_nat
        mov     rcx, [r13+16]
        add     rcx, r14
        cmp     qword [rcx], 9
        jne     .no_nat
        mov     rdx, [rcx+8]
        inc     rdx
        mov     rax, 9
        xor     ecx, ecx
        xor     r8d, r8d
        call    emit4
        mov     qword [rel stepKind], 6
        jmp     .nat_done
.nat_bin:
        cmp     qword [rax], 5
        jne     .no_nat
        mov     r15, rax
        mov     rcx, [rax+8]
        add     rcx, r14
        cmp     qword [rcx], 4
        jne     .no_nat
        mov     rbx, [rcx+8]
        mov     rcx, rbx
        call    findNatOp
        cmp     rax, -1
        jne     .nat_bin_map
        mov     rax, rbx
.nat_bin_map:
        mov     rbx, rax
        cmp     rbx, 51
        jb      .no_nat
        cmp     rbx, 64
        ja      .no_nat
        mov     rcx, [r15+16]
        add     rcx, r14
        cmp     qword [rcx], 9
        jne     .no_nat
        mov     r12, [rcx+8]
        mov     rcx, [r13+16]
        add     rcx, r14
        cmp     qword [rcx], 9
        jne     .no_nat
        mov     r13, [rcx+8]
        cmp     rbx, 51
        je      .nat_add
        cmp     rbx, 52
        je      .nat_sub
        cmp     rbx, 53
        je      .nat_mul
        cmp     rbx, 54
        je      .nat_div
        cmp     rbx, 55
        je      .nat_mod
        cmp     rbx, 56
        je      .nat_beq
        cmp     rbx, 57
        je      .nat_ble
        cmp     rbx, 58
        je      .nat_and
        cmp     rbx, 59
        je      .nat_or
        cmp     rbx, 60
        je      .nat_xor
        cmp     rbx, 61
        je      .nat_shl
        cmp     rbx, 62
        je      .nat_shr
        cmp     rbx, 63
        je      .nat_gcd
        ; 64: Nat.pow（仅 64 位可容纳的小情形）
        mov     rcx, r13
        mov     rdx, 1
        test    rcx, rcx
        jz      .nat_emit
.nat_pow_loop:
        imul    rdx, r12
        dec     rcx
        jnz     .nat_pow_loop
        jmp     .nat_emit
.nat_shr:
        mov     rcx, r13
        mov     rdx, r12
        shr     rdx, cl
        jmp     .nat_emit
.nat_gcd:
        mov     rcx, r12
        mov     rdx, r13
.nat_gcd_loop:
        test    rdx, rdx
        jz      .nat_gcd_done
        mov     rax, rcx
        xor     edx, edx
        div     r13
        mov     rcx, r13
        mov     r13, rdx
        jmp     .nat_gcd_loop
.nat_gcd_done:
        mov     rdx, rcx
        jmp     .nat_emit
.nat_add:
        mov     rdx, r12
        add     rdx, r13
        jmp     .nat_emit
.nat_sub:
        mov     rdx, r12
        cmp     rdx, r13
        jae     .nat_sub_ok
        xor     edx, edx
        jmp     .nat_emit
.nat_sub_ok:
        sub     rdx, r13
        jmp     .nat_emit
.nat_mul:
        mov     rdx, r12
        imul    rdx, r13
        jmp     .nat_emit
.nat_div:
        test    r13, r13
        jz      .nat_div_z
        mov     rax, r12
        xor     edx, edx
        div     r13
        mov     rdx, rax
        jmp     .nat_emit
.nat_div_z:
        xor     edx, edx
        jmp     .nat_emit
.nat_mod:
        test    r13, r13
        jz      .nat_mod_z
        mov     rax, r12
        xor     edx, edx
        div     r13
        jmp     .nat_emit
.nat_mod_z:
        mov     rdx, r12
        jmp     .nat_emit
.nat_and:
        mov     rdx, r12
        and     rdx, r13
        jmp     .nat_emit
.nat_or:
        mov     rdx, r12
        or      rdx, r13
        jmp     .nat_emit
.nat_xor:
        mov     rdx, r12
        xor     rdx, r13
        jmp     .nat_emit
.nat_shl:
        mov     rcx, r13
        mov     rdx, r12
        shl     rdx, cl
        jmp     .nat_emit
.nat_beq:
        cmp     r12, r13
        jne     .nat_false
        jmp     .nat_true
.nat_ble:
        cmp     r12, r13
        ja      .nat_false
.nat_true:
        mov     rbx, 70
        jmp     .nat_bool
.nat_false:
        mov     rbx, 71
.nat_bool:
        mov     rax, 31
        xor     edx, edx
        xor     ecx, ecx
        xor     r8d, r8d
        call    emit4
        mov     rdx, rbx
        mov     rcx, rax
        mov     rax, 4
        xor     r8d, r8d
        call    emit4
        mov     qword [rel stepKind], 6
        jmp     .nat_done
.nat_emit:
        mov     rax, 9
        xor     ecx, ecx
        xor     r8d, r8d
        call    emit4
        mov     qword [rel stepKind], 6
.nat_done:
        mov     [rel betaRootVal], rax
        mov     rax, [rel betaLen]
        lea     rax, [rax*2+1]
        jmp     .out
.no_nat:
        ; 深层 head delta：重建 App(body, args...)
        inc     qword [rel deepEnter]
        mov     r12, [rel headNode]
        cmp     qword [r12], 4
        je      .d_isconst
        inc     qword [rel projNoTag]
        jmp     .beta
.d_isconst:
        mov     rcx, [r12+8]
        call    findBody
        cmp     rax, -1
        jne     .d_bodyok
        inc     qword [rel projNoSpine]
        jmp     .beta
.d_bodyok:
        inc     qword [rel projOob]
        mov     qword [rel stepKind], 1
        mov     qword [rel replacePtr], 0
        mov     qword [rel replaceWith], 0
        mov     qword [rel subst], 0
        mov     qword [rel argN], 0
        mov     qword [rel betaLen], 0
        ; body 在表中：子节点偏移相对 tblOrigBase（=0 时退回 ibase）
        mov     qword [rel substDepth], 0
        mov     rcx, [rel tblOrigBase]
        test    rcx, rcx
        jnz     .dbo_have
        mov     rcx, r14
.dbo_have:
        mov     [rel curBase], rcx
        mov     rcx, rax
        call    copyNode
        mov     r15, rax
        mov     rax, r14
        mov     [rel curBase], rax
        mov     r13, [rel spineN]
        mov     qword [rel dbgFirst], 0
.deep_loop:
        test    r13, r13
        jz      .deep_done
        dec     r13
        lea     r10, [rel spineArgs]
        mov     rcx, [r10 + r13*8]
        add     rcx, r14
        cmp     qword [rel dbgFirst], 0
        jne     .dfirst_done
        mov     [rel pRootTag], r13
        mov     [rel pStructTag], rcx
        mov     qword [rel dbgFirst], 1
.dfirst_done:
        push    r13
        call    copyNode
        pop     r13
        cmp     qword [rel dbgFirst], 1
        jne     .dcopy_done
        mov     [rel pStructOff], rax
        mov     qword [rel dbgFirst], 2
.dcopy_done:
        mov     rdx, r15
        mov     rcx, rax
        mov     rax, 5
        xor     r8d, r8d
        push    r13
        call    emit4
        pop     r13
        mov     r15, rax
        jmp     .deep_loop
.deep_done:
        inc     qword [rel projOk]
        mov     [rel betaRootVal], r15
        mov     rax, [rel betaLen]
        lea     rax, [rax*2+1]
        jmp     .out
.beta_head:
        ; 多参数/嵌套 lambda 的 betaRev（对齐 Lean 的 Expr.betaRev）
        inc     qword [rel cBetaHead]
        cmp     qword [r13], 5
        jne     .beta
        mov     rax, [rel spineN]
        test    rax, rax
        jz      .beta
        mov     [rel brN], rax
        mov     r12, [rel headNode]
        cmp     qword [r12], 6
        jne     .beta
        ; spineArgs（最外层在前）反转成 first-to-last 存进 iotaFinal
        mov     r9, [rel brN]
        lea     r11, [rel spineArgs]
        lea     r8,  [rel iotaFinal]
        xor     rax, rax
.br_cp:
        cmp     rax, r9
        jae     .br_cp_done
        mov     rcx, r9
        sub     rcx, rax
        dec     rcx
        mov     rcx, [r11 + rcx*8]
        mov     [r8 + rax*8], rcx
        inc     rax
        jmp     .br_cp
.br_cp_done:
        ; r = copy(body(headLam), subst=arg0)
        inc     qword [rel cBrCp]
        mov     qword [rel dbgCallN], 0
        mov     qword [rel logOn], 1
        mov     [rel curBase], r14
        mov     rcx, [r12+16]
        add     rcx, r14
        lea     r11, [rel iotaFinal]
        mov     r11, [r11]
        add     r11, r14
        mov     [rel subst], r11
        mov     [rel dbgF1], rcx
        mov     [rel dbgF2], r11
        call    copyNode
        mov     qword [rel subst], 0
        mov     [rel brAcc], rax
        mov     qword [rel brK], 1
.br_strip:
        inc     qword [rel cBrStrip]
        mov     rax, [rel brN]
        mov     [rel dBrN], rax
        mov     rax, [rel brK]
        mov     [rel dBrK], rax
        mov     rax, [rel brAcc]
        mov     [rel dBrAcc], rax
        mov     rbx, [rel obase]
        add     rbx, [rel brAcc]
        mov     rax, [rbx]
        mov     [rel dBrTag], rax
        mov     rax, [rel brK]
        cmp     rax, [rel brN]
        jae     .br_done
        ; 当前 r 在输出缓冲；tag==6 则继续剥一层
        mov     rbx, [rel obase]
        add     rbx, [rel brAcc]
        cmp     qword [rbx], 6
        jne     .br_apply
        mov     rax, [rel obase]
        mov     [rel curBase], rax
        mov     rcx, [rbx+16]
        add     rcx, rax
        mov     rax, [rel brK]
        lea     r11, [rel iotaFinal]
        mov     r11, [r11 + rax*8]
        add     r11, r14
        mov     [rel subst], r11
        call    copyNode
        mov     qword [rel subst], 0
        mov     [rel brAcc], rax
        inc     qword [rel brK]
        jmp     .br_strip
.br_apply:
        mov     rax, [rel brK]
        cmp     rax, [rel brN]
        jae     .br_done
        mov     [rel curBase], r14
        lea     r11, [rel iotaFinal]
        mov     rcx, [r11 + rax*8]
        add     rcx, r14
        call    copyNode
        mov     rcx, rax
        mov     rdx, [rel brAcc]
        mov     rax, 5
        xor     r8d, r8d
        call    emit4
        mov     [rel brAcc], rax
        inc     qword [rel brK]
        jmp     .br_apply
.br_done:
        inc     qword [rel cBrDone]
        mov     qword [rel logOn], 0
        mov     rax, [rel brAcc]
        mov     qword [rel stepKind], 4
        mov     [rel betaRootVal], rax
        mov     rax, [rel betaLen]
        lea     rax, [rax*2+1]
        jmp     .out
.beta:
        inc     qword [rel cBetaFallback]
        mov     rcx, r14
        sub     rcx, 24
        mov     rdx, r13
        sub     rdx, r14
        shl     rdx, 1
        or      rdx, 1
        mov     r8, [rel tblPtr]
        sub     r8, r14
        shl     r8, 1
        or      r8, 1
        call    l_exprBetaBaT
        jmp     .out
.iota:
        mov     rcx, r14
        sub     rcx, 24
        mov     rdx, r13
        sub     rdx, r14
        shl     rdx, 1
        or      rdx, 1
        mov     r8, [rel tblPtr]
        sub     r8, r14
        shl     r8, 1
        or      r8, 1
        call    l_exprIotaBaT
        jmp     .out
.proj:
        mov     rcx, r14
        sub     rcx, 24
        mov     rdx, r13
        sub     rdx, r14
        shl     rdx, 1
        or      rdx, 1
        mov     r8, [rel tblPtr]
        sub     r8, r14
        shl     r8, 1
        or      r8, 1
        call    l_exprProjBaT
.out:
        pop     r15
        pop     r14
        pop     r13
        pop     r12
        pop     rbx
        ret

; ---------------------------------------------------------------- l_exprWhnfBaT
; rcx = ba, rdx = off, r8 = tbl, r9 = fuel -> boxed len；root/base 用 getter 取
l_exprWhnfBaT:
        push    rbx
        push    r12
        push    r13
        push    r14
        push    r15
        sub     rsp, 8
        mov     r15, r9
        shr     r15, 1
        mov     qword [rel dbgRingN], 0
        mov     r13, rcx
        lea     r12, [rcx+24]
        mov     rax, [rel tblForce]
        test    rax, rax
        jz      .whnf_tbl_arg
        mov     [rel whnfTblAbs], rax
        mov     rax, [rel tblOrigBase]
        mov     [rel whnfTblOrig], rax
        jmp     .whnf_tbl_ready
.whnf_tbl_arg:
        mov     rax, r8
        sar     rax, 1
        add     rax, r12
        mov     [rel whnfTblAbs], rax
        mov     [rel whnfTblOrig], r12
.whnf_tbl_ready:
        mov     rbx, rdx
        shr     rbx, 1
        xor     r14, r14
.loop:
        test    r15, r15
        jz      .done
        dec     r15
        test    r14, r14
        jnz     .useB
        lea     r11, [rel whnfA]
        jmp     .haveBuf
.useB:
        lea     r11, [rel whnfB]
.haveBuf:
        add     r11, 24
        mov     [rel whnfBase], r11
        mov     [rel obase], r11
        mov     [rel obaseOverride], r11
        mov     rax, [rel whnfTblAbs]
        mov     [rel tblForce], rax
        mov     rax, [rel whnfTblOrig]
        mov     [rel tblOrigBase], rax
        xor     r8, r8
        mov     rcx, r13
        mov     rdx, rbx
        shl     rdx, 1
        or      rdx, 1
        push    rcx
        push    rdx
        call    l_exprStepBaT
        pop     rdx
        pop     rcx
        mov     qword [rel obaseOverride], 0
        mov     qword [rel tblForce], 0
        ; 记录：输入基址、输入根偏移、返回长度、stepKind、noCopy、新根
        mov     r9, [rel dbgRingN]
        cmp     r9, 15
        jae     .no_ring
        shl     r9, 6
        lea     r10, [rel dbgRing]
        mov     [r10 + r9 + 0], rcx
        mov     [r10 + r9 + 8], rbx
        mov     [r10 + r9 + 16], rax
        mov     r11, [rel stepKind]
        mov     [r10 + r9 + 24], r11
        mov     r11, [rel noCopy]
        mov     [r10 + r9 + 32], r11
        mov     r11, [rel betaRootVal]
        mov     [r10 + r9 + 40], r11
        mov     r11, [rel betaLen]
        mov     [r10 + r9 + 48], r11
        inc     qword [rel dbgRingN]
.no_ring:
        shr     rax, 1
        mov     [rel whnfLen], rax
        mov     r10, [rel betaRootVal]
        mov     [rel whnfRoot], r10
        test    r14, r14
        jnz     .no_it1_dbg
        mov     rax, [rel whnfBase]
        mov     [rel it1Base], rax
        mov     [rel it1Root], r10
.no_it1_dbg:
        cmp     qword [rel noCopy], 0
        jne     .done
        mov     r12, [rel whnfBase]
        mov     r13, r12
        sub     r13, 24
        mov     rbx, r10
        xor     r14, 1
        jmp     .loop
.done:
        mov     rax, [rel whnfLen]
        lea     rax, [rax*2+1]
        add     rsp, 8
        pop     r15
        pop     r14
        pop     r13
        pop     r12
        pop     rbx
        ret

; ---------------------------------------------------------------- getters
; rcx = index（装箱），rdx = 依赖参数（忽略）
l_whnfByte:
        shr     rcx, 1
        mov     rax, [rel whnfBase]
        movzx   eax, byte [rax+rcx]
        lea     rax, [rax*2+1]
        ret

l_dbgRingN:
        mov     rax, [rel dbgRingN]
        lea     rax, [rax*2+1]
        ret
l_dbgRingI:
        shr     rcx, 1
        cmp     rcx, 63
        jbe     .ri_ok
        mov     rcx, 63
.ri_ok:
        lea     rax, [rel dbgRing]
        mov     rax, [rax + rcx*8]
        lea     rax, [rax*2+1]
        ret
l_dbgRootRaw:
        mov     rax, [rel dbgRoot]
        lea     rax, [rax*2+1]
        ret

l_dbgVals:
        mov     rax, [rel dbgRoot]
        sub     rax, [rel dbgIbase]
        lea     rax, [rax*2+1]
        ret

l_dbgCopy:
        push    rbx
        push    r12
        lea     rax, [rcx+24]
        mov     [rel ibase], rax
        mov     [rel curBase], rax
        mov     qword [rel betaLen], 0
        SET_OBASE
        mov     qword [rel replacePtr], 0
        mov     qword [rel replaceWith], 0
        mov     qword [rel subst], 0
        mov     qword [rel argN], 0
        mov     rcx, rdx
        shr     rcx, 1
        add     rcx, rax
        call    copyNode
        mov     [rel betaRootVal], rax
        mov     rax, [rel betaLen]
        lea     rax, [rax*2+1]
        pop     r12
        pop     rbx
        ret

l_dbgHeadAbs:
        mov     rax, [rel dbgHead]
        lea     rax, [rax*2+1]
        ret

l_dbgBaseAbs:
        mov     rax, [rel dbgIbase]
        lea     rax, [rax*2+1]
        ret

l_dbgHeadV:
        mov     rax, [rel dbgHead]
        sub     rax, [rel dbgIbase]
        lea     rax, [rax*2+1]
        ret

l_it1Base:
        mov     rax, [rel it1Base]
        lea     rax, [rax*2+1]
        ret

l_it1Root:
        mov     rax, [rel it1Root]
        lea     rax, [rax*2+1]
        ret

l_spineWalkVal:
        mov     rax, [rel spineWalk]
        lea     rax, [rax*2+1]
        ret

l_spineNoAppVal:
        mov     rax, [rel spineNoApp]
        lea     rax, [rax*2+1]
        ret

l_deepEnterVal:
        mov     rax, [rel deepEnter]
        lea     rax, [rax*2+1]
        ret

l_stepCallsVal:
        mov     rax, [rel stepCalls]
        lea     rax, [rax*2+1]
        ret

l_dbgAV:
        mov     rax, [rel dbgA]
        lea     rax, [rax*2+1]
        ret

l_dbgBV:
        mov     rax, [rel dbgB]
        lea     rax, [rax*2+1]
        ret

l_dbgCV:
        mov     rax, [rel dbgC]
        lea     rax, [rax*2+1]
        ret

l_dbgDV:
        mov     rax, [rel dbgD]
        lea     rax, [rax*2+1]
        ret

l_recLookupsV:
        mov     rax, [rel recLookups]
        lea     rax, [rax*2+1]
        ret

l_recFoundV:
        mov     rax, [rel recFound]
        lea     rax, [rax*2+1]
        ret
l_ncBetaV:
        mov     rax, [rel ncBeta]
        lea     rax, [rax*2+1]
        ret
l_dbgF1V:
        mov     rax, [rel dbgF1]
        lea     rax, [rax*2+1]
        ret
l_dI0V:
        mov     rax, [rel dI0]
        lea     rax, [rax*2+1]
        ret
l_dI1V:
        mov     rax, [rel dI1]
        lea     rax, [rax*2+1]
        ret
l_dI2V:
        mov     rax, [rel dI2]
        lea     rax, [rax*2+1]
        ret
l_dI3V:
        mov     rax, [rel dI3]
        lea     rax, [rax*2+1]
        ret
l_dIPosV:
        mov     rax, [rel dIPos]
        lea     rax, [rax*2+1]
        ret
l_dIArgV:
        mov     rax, [rel dIArg]
        lea     rax, [rax*2+1]
        ret
l_dBrNV:
        mov     rax, [rel dBrN]
        lea     rax, [rax*2+1]
        ret
l_dBrKV:
        mov     rax, [rel dBrK]
        lea     rax, [rax*2+1]
        ret
l_dBrAccV:
        mov     rax, [rel dBrAcc]
        lea     rax, [rax*2+1]
        ret
l_dBrTagV:
        mov     rax, [rel dBrTag]
        lea     rax, [rax*2+1]
        ret
l_dArgNV:
        mov     rax, [rel dArgN]
        lea     rax, [rax*2+1]
        ret
l_dArgDepthI:
        shr     rcx, 1
        lea     rax, [rel dArgDepth]
        mov     rax, [rax + rcx*8]
        lea     rax, [rax*2+1]
        ret
l_dArgOffI:
        shr     rcx, 1
        lea     rax, [rel dArgOff]
        mov     rax, [rax + rcx*8]
        lea     rax, [rax*2+1]
        ret
l_cCopyTotalV:
        mov     rax, [rel cCopyTotal]
        lea     rax, [rax*2+1]
        ret
l_cBetaHeadV:
        mov     rax, [rel cBetaHead]
        lea     rax, [rax*2+1]
        ret
l_cBrCpV:
        mov     rax, [rel cBrCp]
        lea     rax, [rax*2+1]
        ret
l_cBrStripV:
        mov     rax, [rel cBrStrip]
        lea     rax, [rax*2+1]
        ret
l_cBrDoneV:
        mov     rax, [rel cBrDone]
        lea     rax, [rax*2+1]
        ret
l_cBetaFallbackV:
        mov     rax, [rel cBetaFallback]
        lea     rax, [rax*2+1]
        ret
l_dbgCallNV:
        mov     rax, [rel dbgCallN]
        lea     rax, [rax*2+1]
        ret
l_dbgCallOffI:
        shr     rcx, 1
        lea     rax, [rel dbgCallOff]
        mov     rax, [rax + rcx*8]
        lea     rax, [rax*2+1]
        ret
l_dbgCallCBI:
        shr     rcx, 1
        lea     rax, [rel dbgCallCB]
        mov     rax, [rax + rcx*8]
        lea     rax, [rax*2+1]
        ret
l_dbgCallTagI:
        shr     rcx, 1
        lea     rax, [rel dbgCallTag]
        mov     rax, [rax + rcx*8]
        lea     rax, [rax*2+1]
        ret
l_dbgF2V:
        mov     rax, [rel dbgF2]
        lea     rax, [rax*2+1]
        ret
l_dbgF3V:
        mov     rax, [rel dbgF3]
        lea     rax, [rax*2+1]
        ret
l_dbgF4V:
        mov     rax, [rel dbgF4]
        lea     rax, [rax*2+1]
        ret
l_ncProjV:
        mov     rax, [rel ncProj]
        lea     rax, [rax*2+1]
        ret

l_pRootTag:
        mov     rax, [rel pRootTag]
        lea     rax, [rax*2+1]
        ret

l_pStructTag:
        mov     rax, [rel pStructTag]
        lea     rax, [rax*2+1]
        ret

l_pStructOff:
        mov     rax, [rel pStructOff]
        lea     rax, [rax*2+1]
        ret

l_pRootOff:
        mov     rax, [rel pRootOff]
        lea     rax, [rax*2+1]
        ret

l_deepEnterV:
        mov     rax, [rel deepEnter]
        lea     rax, [rax*2+1]
        ret

l_projStats:
        mov     rax, [rel projOk]
        lea     rax, [rax*2+1]
        ret

l_projNoTag:
        mov     rax, [rel projNoTag]
        lea     rax, [rax*2+1]
        ret

l_projNoSpine:
        mov     rax, [rel projNoSpine]
        lea     rax, [rax*2+1]
        ret

l_projOob:
        mov     rax, [rel projOob]
        lea     rax, [rax*2+1]
        ret

l_deepHitsVal:
        mov     rax, [rel deepHits]
        lea     rax, [rax*2+1]
        ret

l_replHitsVal:
        mov     rax, [rel replHits]
        lea     rax, [rax*2+1]
        ret

l_bodyHitsVal:
        mov     rax, [rel bodyHits]
        lea     rax, [rax*2+1]
        ret

l_recHitsVal:
        mov     rax, [rel recHits]
        lea     rax, [rax*2+1]
        ret

l_noCopyVal:
        mov     rax, [rel noCopy]
        lea     rax, [rax*2+1]
        ret

l_whnfRoot:
        mov     rax, [rel whnfRoot]
        lea     rax, [rax*2+1]
        ret

; ---------------------------------------------------------------- l_exprBetaBa
; rcx = ba, rdx = off -> lean_object*（len）
l_exprBetaBa:
        xor     r8d, r8d
        jmp     l_exprBetaBaT

; rcx = ba, rdx = off, r8 = table off
l_exprBetaBaT:
        push    rbx
        push    r12
        push    r13
        push    r14
        lea     rax, [rcx+24]
        mov     [rel ibase], rax
        mov     [rel curBase], rax
        mov     r14, rax
        mov     qword [rel betaLen], 0
        SET_OBASE
        mov     qword [rel subst], 0
        mov     qword [rel replacePtr], 0
        mov     qword [rel replaceWith], 0
        mov     qword [rel argN], 0
        mov     rax, [rel tblForce]
        test    rax, rax
        jz      .tbl_compute
        mov     [rel tblPtr], rax
        jmp     .tbl_ready
.tbl_compute:
        mov     rax, r8
        sar     rax, 1
        add     rax, r14
        mov     [rel tblPtr], rax
        mov     [rel tblOrigBase], r14
.tbl_ready:
        mov     rbx, rdx
        shr     rbx, 1
        add     rbx, r14                ; 根节点指针
        cmp     qword [rbx], 5
        jne     .maybe_let
        mov     r12, [rbx+8]
        add     r12, r14
        cmp     qword [r12], 6
        je      .app_lam
        cmp     qword [r12], 4
        je      .direct_const
        jmp     .nocopy
.direct_const:
        mov     rcx, [r12+8]
        call    findBody
        cmp     rax, -1
        je      .nocopy
        mov     rdx, rax
        mov     qword [rel stepKind], 1
        mov     [rel replacePtr], r12
        mov     [rel replaceWith], rdx
        mov     rcx, rbx
        call    copyNode
        jmp     .done
.app_lam:
        mov     qword [rel stepKind], 4
        mov     [rel dbgF1], r12
        mov     rax, [r12]
        mov     [rel dbgF2], rax
        mov     rax, [r12+16]
        mov     [rel dbgF3], rax
        mov     rax, [rbx+16]
        mov     [rel dbgF4], rax
        mov     r13, [r12+16]
        add     r13, r14                ; body
        mov     rcx, [rbx+16]
        add     rcx, r14
        mov     [rel subst], rcx
        mov     rcx, r13
        call    copyNode
        jmp     .done
.maybe_let:
        cmp     qword [rbx], 8
        jne     .maybe_const
        mov     qword [rel stepKind], 5
        mov     qword [rel substDepth], 0
        mov     rcx, [rbx+16]
        add     rcx, r14
        mov     [rel subst], rcx
        mov     rcx, [rbx+24]
        add     rcx, r14
        call    copyNode
        jmp     .done
.maybe_const:
        cmp     qword [rbx], 4
        jne     .nocopy
        mov     rcx, [rbx+8]
        call    findBody
        cmp     rax, -1
        je      .nocopy
        mov     qword [rel stepKind], 1
        mov     rcx, rax
        call    copyNode
        jmp     .done
.nocopy:
        inc     qword [rel ncBeta]
        mov     qword [rel noCopy], 1
        mov     rcx, rbx
        call    copyNode
.done:
        mov     [rel betaRootVal], rax
        mov     rax, [rel betaLen]
        lea     rax, [rax*2+1]
        pop     r14
        pop     r13
        pop     r12
        pop     rbx
        ret

; ---------------------------------------------------------------- l_betaByte
; lean_object* l_betaByte(lean_object* i) -> lean_object*（byte）
l_betaByte:
        shr     rcx, 1
        mov     rax, [rel betaOut]
        movzx   eax, byte [rax+rcx]
        lea     rax, [rax*2+1]
        ret

; ---------------------------------------------------------------- 其他 getter
l_betaRoot:
        mov     rax, [rel betaRootVal]
        lea     rax, [rax*2+1]
        ret

l_recLookups:
        mov     rax, [rel recLookups]
        lea     rax, [rax*2+1]
        ret

l_recFound:
        mov     rax, [rel recFound]
        lea     rax, [rax*2+1]
        ret

l_hasGE1:
l_hasBvar:
l_copyAt:
l_outPtr:
        xor     eax, eax
        lea     rax, [rax*2+1]
        ret