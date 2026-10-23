	.intel_syntax noprefix
	.globl ptx_put, ptx_put_u32, ptx_emit_elementwise

	.section .rodata
ptx_head:
	.asciz ".version 7.0\n.target sm_"
ptx_entry:
	.asciz "\n.address_size 64\n.visible .entry "
ptx_body:
	.ascii "(.param .u64 a, .param .u64 b, .param .u64 c, .param .u32 n)\n{\n"
	.ascii ".reg .pred %p<2>;\n.reg .b32 %r<6>;\n.reg .f32 %f<4>;\n.reg .b64 %rd<10>;\n"
	.ascii "ld.param.u64 %rd1, [a];\nld.param.u64 %rd2, [b];\nld.param.u64 %rd3, [c];\nld.param.u32 %r1, [n];\n"
	.ascii "mov.u32 %r2, %ctaid.x;\nmov.u32 %r3, %ntid.x;\nmov.u32 %r4, %tid.x;\nmad.lo.s32 %r5, %r2, %r3, %r4;\n"
	.ascii "setp.ge.u32 %p1, %r5, %r1;\n@%p1 bra DONE;\n"
	.ascii "cvta.to.global.u64 %rd4, %rd1;\ncvta.to.global.u64 %rd5, %rd2;\ncvta.to.global.u64 %rd6, %rd3;\n"
	.ascii "mul.wide.u32 %rd7, %r5, 4;\nadd.s64 %rd8, %rd4, %rd7;\nld.global.f32 %f1, [%rd8];\n"
	.asciz "add.s64 %rd8, %rd5, %rd7;\nld.global.f32 %f2, [%rd8];\n"
ptx_tail:
	.asciz " %f3, %f1, %f2;\nadd.s64 %rd8, %rd6, %rd7;\nst.global.f32 [%rd8], %f3;\nDONE:\nret;\n}\n"

	.text
# ptx_put: rdi = destination, rsi = NUL-terminated source; returns rdi past the copy (no NUL written)
ptx_put:
	mov al, [rsi]
	test al, al
	jz 1f
	mov [rdi], al
	inc rdi
	inc rsi
	jmp ptx_put
1:
	mov rax, rdi
	ret

# ptx_put_u32: rdi = destination, esi = value; returns rax = rdi past the digits
ptx_put_u32:
	mov eax, esi
	mov ecx, 10
	lea r8, [rsp - 16]
	mov r9, r8
1:
	xor edx, edx
	div ecx
	add dl, '0'
	dec r9
	mov [r9], dl
	test eax, eax
	jnz 1b
2:
	mov al, [r9]
	mov [rdi], al
	inc rdi
	inc r9
	cmp r9, r8
	jb 2b
	mov rax, rdi
	ret

# ptx_emit_elementwise: rdi = buffer, esi = sm (major*10+minor), rdx = kernel name, rcx = f32 instruction ("add.f32")
# writes a NUL-terminated PTX module with one entry name(a, b, c, n): c[i] = op(a[i], b[i]); returns rax = length
ptx_emit_elementwise:
	push rbx
	push r12
	push r13
	push r14
	mov rbx, rdi
	mov r12d, esi
	mov r13, rdx
	mov r14, rcx
	lea rsi, [rip + ptx_head]
	call ptx_put
	mov rdi, rax
	mov esi, r12d
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + ptx_entry]
	call ptx_put
	mov rdi, rax
	mov rsi, r13
	call ptx_put
	mov rdi, rax
	lea rsi, [rip + ptx_body]
	call ptx_put
	mov rdi, rax
	mov rsi, r14
	call ptx_put
	mov rdi, rax
	lea rsi, [rip + ptx_tail]
	call ptx_put
	mov byte ptr [rax], 0
	sub rax, rbx
	pop r14
	pop r13
	pop r12
	pop rbx
	ret

	.section .rodata
mv_entry:
	.asciz "\n.address_size 64\n.visible .entry "
mv_body:
	.ascii "(.param .u64 w, .param .u64 x, .param .u64 y, .param .u32 rows, .param .u32 cols)\n{\n"
	.ascii ".reg .pred %p<3>;\n.reg .b32 %r<12>;\n.reg .f32 %f<8>;\n.reg .b64 %rd<20>;\n"
	.ascii "ld.param.u64 %rd1, [w];\nld.param.u64 %rd2, [x];\nld.param.u64 %rd3, [y];\n"
	.ascii "ld.param.u32 %r1, [rows];\nld.param.u32 %r2, [cols];\n"
	.ascii "mul.wide.u32 %rd14, %r1, %r2;\nshr.u64 %rd15, %rd14, 62;\nsetp.ne.u64 %p1, %rd15, 0;\n@%p1 bra DONE;\n"
	.ascii "mov.u32 %r3, %ctaid.x;\nmov.u32 %r4, %ntid.x;\nmov.u32 %r5, %tid.x;\nmul.wide.u32 %rd14, %r3, %r4;\ncvt.u64.u32 %rd15, %r5;\nadd.u64 %rd14, %rd14, %rd15;\nshr.u64 %rd14, %rd14, 5;\ncvt.u64.u32 %rd16, %r1;\n"
	.ascii "and.b32 %r8, %r5, 31;\nsetp.ge.u64 %p1, %rd14, %rd16;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %rd14;\n"
	.ascii "cvta.to.global.u64 %rd4, %rd1;\ncvta.to.global.u64 %rd5, %rd2;\ncvta.to.global.u64 %rd6, %rd3;\n"
	.ascii "mul.wide.u32 %rd7, %r7, %r2;\nshl.b64 %rd7, %rd7, 2;\nadd.s64 %rd8, %rd4, %rd7;\n"
	.ascii "mov.f32 %f5, 0f00000000;\nmov.u64 %rd18, 0;\ncvt.u64.u32 %rd16, %r2;\n"
	.ascii "TILE:\nsetp.ge.u64 %p2, %rd18, %rd16;\n@%p2 bra STORE;\n"
	.ascii "mov.f32 %f1, 0f00000000;\nmul.wide.u32 %rd17, %r8, 32;\nadd.u64 %rd17, %rd17, %rd18;\nadd.u64 %rd19, %rd17, 32;\n"
	.ascii "LOOP:\nsetp.ge.u64 %p2, %rd17, %rd16;\n@%p2 bra REDUCE;\ncvt.u32.u64 %r9, %rd17;\n"
	.ascii "setp.ge.u64 %p2, %rd17, %rd19;\n@%p2 bra REDUCE;\n"
	.ascii "mul.wide.u32 %rd9, %r9, 4;\nadd.s64 %rd10, %rd8, %rd9;\nld.global.f32 %f2, [%rd10];\n"
	.ascii "add.s64 %rd11, %rd5, %rd9;\nld.global.f32 %f3, [%rd11];\nfma.rn.f32 %f1, %f2, %f3, %f1;\n"
	.ascii "add.u64 %rd17, %rd17, 1;\nbra LOOP;\nREDUCE:\nmov.u32 %r10, 0;\n"
	.ascii "GATHER:\nshfl.sync.idx.b32 %f4, %f1, %r10, 31, 0xffffffff;\nadd.rn.f32 %f5, %f5, %f4;\nadd.u32 %r10, %r10, 1;\nsetp.lt.u32 %p2, %r10, 32;\n@%p2 bra GATHER;\n"
	.ascii "add.u64 %rd18, %rd18, 1024;\nbra TILE;\nSTORE:\nmov.f32 %f1, %f5;\n"
	.ascii "setp.ne.u32 %p2, %r8, 0;\n@%p2 bra DONE;\n"
	.asciz "mul.wide.u32 %rd9, %r7, 4;\nadd.s64 %rd10, %rd6, %rd9;\nst.global.f32 [%rd10], %f1;\nDONE:\nret;\n}\n"

	.text
	.globl ptx_emit_matvec_f32
# ptx_emit_matvec_f32: rdi = buffer, esi = sm, rdx = kernel name
# One warp per row; lanes compute consecutive 32-element FMA runs.
# Gather runs in column order; returns rax = PTX length.
ptx_emit_matvec_f32:
	push rbx
	push r12
	push r13
	mov rbx, rdi
	mov r12d, esi
	mov r13, rdx
	lea rsi, [rip + ptx_head]
	call ptx_put
	mov rdi, rax
	mov esi, r12d
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + mv_entry]
	call ptx_put
	mov rdi, rax
	mov rsi, r13
	call ptx_put
	mov rdi, rax
	lea rsi, [rip + mv_body]
	call ptx_put
	mov byte ptr [rax], 0
	sub rax, rbx
	pop r13
	pop r12
	pop rbx
	ret

	.section .rodata
q8_body:
	.ascii "(.param .u64 w, .param .u64 x, .param .u64 y, .param .u32 rows, .param .u32 cols)\n{\n"
	.ascii ".reg .pred %p<3>;\n.reg .b16 %h<2>;\n.reg .b32 %r<14>;\n.reg .f32 %f<12>;\n.reg .b64 %rd<20>;\n"
	.ascii "ld.param.u64 %rd1, [w];\nld.param.u64 %rd2, [x];\nld.param.u64 %rd3, [y];\n"
	.ascii "ld.param.u32 %r1, [rows];\nld.param.u32 %r2, [cols];\n"
	.ascii "mov.u32 %r3, %ctaid.x;\nmov.u32 %r4, %ntid.x;\nmov.u32 %r5, %tid.x;\nmul.wide.u32 %rd14, %r3, %r4;\ncvt.u64.u32 %rd15, %r5;\nadd.u64 %rd14, %rd14, %rd15;\ncvt.u64.u32 %rd16, %r1;\n"
	.ascii "setp.ge.u64 %p1, %rd14, %rd16;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %rd14;\n"
	.ascii "cvta.to.global.u64 %rd4, %rd1;\ncvta.to.global.u64 %rd5, %rd2;\ncvta.to.global.u64 %rd6, %rd3;\n"
	.ascii "shr.u32 %r10, %r2, 5;\nmul.wide.u32 %rd15, %r10, 34;\ncvt.u64.u32 %rd16, %r1;\nmul.hi.u64 %rd17, %rd16, %rd15;\nsetp.ne.u64 %p1, %rd17, 0;\n@%p1 bra DONE;\nmul.lo.u64 %rd7, %rd14, %rd15;\nadd.s64 %rd8, %rd4, %rd7;\n"
	.ascii "mov.f32 %f5, 0f00000000;\nmov.u64 %rd18, 0;\ncvt.u64.u32 %rd16, %r10;\n"
	.ascii "TILE:\nsetp.ge.u64 %p2, %rd18, %rd16;\n@%p2 bra STORE;\nmov.u64 %rd17, %rd18;\nmov.f32 %f1, 0f00000000;\n"
	.ascii "cvt.u32.u64 %r9, %rd17;\nmul.wide.u32 %rd9, %r9, 34;\nadd.s64 %rd10, %rd8, %rd9;\nld.global.b16 %h1, [%rd10];\ncvt.f32.f16 %f2, %h1;\nmov.u32 %r11, 0;\n"
	.ascii "shl.b32 %r13, %r9, 5;\n"
	.ascii "mul.wide.u32 %rd13, %r13, 4;\n"
	.ascii "add.s64 %rd13, %rd5, %rd13;\n"
	.ascii "ld.global.v4.f32 {%f8, %f9, %f10, %f11}, [%rd13+0];\n"
	.ascii "ld.global.s8 %r12, [%rd10+2];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f8, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+3];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f9, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+4];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f10, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+5];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f11, %f1;\n"
	.ascii "ld.global.v4.f32 {%f8, %f9, %f10, %f11}, [%rd13+16];\n"
	.ascii "ld.global.s8 %r12, [%rd10+6];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f8, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+7];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f9, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+8];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f10, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+9];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f11, %f1;\n"
	.ascii "ld.global.v4.f32 {%f8, %f9, %f10, %f11}, [%rd13+32];\n"
	.ascii "ld.global.s8 %r12, [%rd10+10];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f8, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+11];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f9, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+12];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f10, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+13];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f11, %f1;\n"
	.ascii "ld.global.v4.f32 {%f8, %f9, %f10, %f11}, [%rd13+48];\n"
	.ascii "ld.global.s8 %r12, [%rd10+14];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f8, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+15];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f9, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+16];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f10, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+17];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f11, %f1;\n"
	.ascii "ld.global.v4.f32 {%f8, %f9, %f10, %f11}, [%rd13+64];\n"
	.ascii "ld.global.s8 %r12, [%rd10+18];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f8, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+19];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f9, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+20];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f10, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+21];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f11, %f1;\n"
	.ascii "ld.global.v4.f32 {%f8, %f9, %f10, %f11}, [%rd13+80];\n"
	.ascii "ld.global.s8 %r12, [%rd10+22];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f8, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+23];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f9, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+24];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f10, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+25];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f11, %f1;\n"
	.ascii "ld.global.v4.f32 {%f8, %f9, %f10, %f11}, [%rd13+96];\n"
	.ascii "ld.global.s8 %r12, [%rd10+26];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f8, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+27];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f9, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+28];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f10, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+29];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f11, %f1;\n"
	.ascii "ld.global.v4.f32 {%f8, %f9, %f10, %f11}, [%rd13+112];\n"
	.ascii "ld.global.s8 %r12, [%rd10+30];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f8, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+31];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f9, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+32];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f10, %f1;\n"
	.ascii "ld.global.s8 %r12, [%rd10+33];\n"
	.ascii "cvt.rn.f32.s32 %f3, %r12;\n"
	.ascii "mul.rn.f32 %f3, %f3, %f2;\n"
	.ascii "fma.rn.f32 %f1, %f3, %f11, %f1;\n"
	.ascii "add.rn.f32 %f5, %f5, %f1;\nadd.u64 %rd18, %rd18, 1;\nbra TILE;\nSTORE:\nmov.f32 %f1, %f5;\n"
	.asciz "mul.wide.u32 %rd9, %r7, 4;\nadd.s64 %rd10, %rd6, %rd9;\nst.global.f32 [%rd10], %f1;\nDONE:\nret;\n}\n"

	.text
	.globl ptx_emit_matvec_q8_0
# ptx_emit_matvec_q8_0: rdi = buffer, esi = sm, rdx = kernel name
# One thread per Q8_0 row; each 34-byte block has an f16 scale and 32 signed weights.
ptx_emit_matvec_q8_0:
	push rbx
	push r12
	push r13
	mov rbx, rdi
	mov r12d, esi
	mov r13, rdx
	lea rsi, [rip + ptx_head]
	call ptx_put
	mov rdi, rax
	mov esi, r12d
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + mv_entry]
	call ptx_put
	mov rdi, rax
	mov rsi, r13
	call ptx_put
	mov rdi, rax
	lea rsi, [rip + q8_body]
	call ptx_put
	mov byte ptr [rax], 0
	sub rax, rbx
	pop r13
	pop r12
	pop rbx
	ret
