| `file` | `export` | `input` | `return` |
| --- | --- | --- | --- |
| `src/sys.s` | `sys_read` | `rdi=fd,rsi=ptr,rdx=len` | `rax=bytes_or_-errno` |
| `src/sys.s` | `sys_write` | `rdi=fd,rsi=ptr,rdx=len` | `rax=bytes_or_-errno` |
| `src/sys.s` | `sys_openat` | `rdi=dirfd,rsi=path,rdx=flags,rcx=mode` | `rax=fd_or_-errno` |
| `src/sys.s` | `sys_close` | `rdi=fd` | `rax=0_or_-errno` |
| `src/sys.s` | `sys_fstat` | `rdi=fd,rsi=stat_ptr` | `rax=0_or_-errno` |
| `src/sys.s` | `sys_lseek` | `rdi=fd,rsi=offset,rdx=whence` | `rax=offset_or_-errno` |
| `src/sys.s` | `sys_mmap` | `rdi=addr,rsi=len,rdx=prot,rcx=flags,r8=fd,r9=offset` | `rax=ptr_or_-errno` |
| `src/sys.s` | `sys_munmap` | `rdi=ptr,rsi=len` | `rax=0_or_-errno` |
| `src/sys.s` | `sys_exit` | `rdi=status` | `noreturn` |
| `src/sys.s` | `sys_exit_group` | `rdi=status` | `noreturn` |
| `src/sys.s` | `file_map` | `rdi=path` | `rax=ptr_or_-errno,rdx=len_or_0` |
| `src/sys.s` | `file_unmap` | `rdi=ptr,rsi=len` | `rax=0_or_-errno` |
| `src/heap.s` | `heap_alloc` | `rdi=bytes` | `rax=ptr_or_-errno` |
| `src/heap.s` | `heap_free` | `rdi=ptr` | `rax=0` |
| `src/heap.s` | `heap_reset` | `none` | `rax=0_or_-errno` |
| `src/fmt.s` | `fmt_write` | `rdi=ptr,rsi=len` | `rax=stderr_bytes_or_-errno` |
| `src/fmt.s` | `fmt_str` | `rdi=nul_terminated_ptr` | `rax=stderr_bytes_or_-errno` |
| `src/fmt.s` | `fmt_u64` | `rdi=u64` | `rax=stderr_bytes_or_-errno` |
| `src/fmt.s` | `fmt_i64` | `rdi=i64` | `rax=stderr_bytes_or_-errno` |
| `src/fmt.s` | `fmt_hex` | `rdi=u64` | `rax=stderr_bytes_or_-errno` |
| `src/fmt.s` | `fmt_f32` | `xmm0=f32` | `rax=stderr_bytes_or_-errno` |
| `src/fmt.s` | `fmt_f64` | `xmm0=f64` | `rax=stderr_bytes_or_-errno` |
| `src/fmt.s` | `fmt_newline` | `none` | `rax=stderr_bytes_or_-errno` |
| `src/args.s` | `args_init` | `rdi=initial_rsp` | `rax=0` |
| `src/args.s` | `args_get` | `rdi=index` | `rax=ptr_or_0` |
| `src/args.s` | `args_env` | `rdi=name` | `rax=value_ptr_or_0` |
| `src/args.s` | `args_equal` | `rdi=cstr,rsi=cstr` | `eax=1_if_equal_else_0` |
| `src/args.s` | `args_dispatch` | `rdi=version_ptr,rsi=version_len` | `rax=exit_status` |

| `contract` | `value` |
| --- | --- |
| `ABI` | `SysV_AMD64` |
| `callee_saved` | `rbx,rbp,r12,r13,r14,r15` |
| `caller_stack_before_call` | `rsp_aligned_16` |
| `syscall_extra_clobbers` | `rcx,r11` |
| `file_map_empty_file` | `rax=0,rdx=0` |
| `heap_alignment` | 16 |
| `heap_zero_size_allocation` | `minimum_16_bytes` |
| `heap_reset` | `invalidates_all_allocated_pointers` |
| `fmt_u64` | `decimal` |
| `fmt_i64` | `signed_decimal` |
| `fmt_hex` | `0x_prefix_and_16_lowercase_digits` |
| `fmt_f32` | `scientific_decimal_9_significant_digits` |
| `fmt_f64` | `scientific_decimal_17_significant_digits` |
| `fmt_float_rounding` | `nearest_ties_even` |
| `fmt_float_specials` | `nan,inf,-inf,0,-0` |
| `numeric_newline` | `separate_fmt_newline_call` |
| `core_libc_dependency` | `none` |
