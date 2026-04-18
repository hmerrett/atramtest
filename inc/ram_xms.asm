; code: language=nasm tabSize=8
; ram_xms.asm - Extended memory (XMS) testing for 286+ systems
; Part of ATRAMTEST - BIOS replacement RAM tester
;
; This file is %included from the main loop in atramtest.asm.
; It detects 286+ CPUs, enables the A20 gate via the 8042 KBC,
; builds a GDT in video RAM, and (in Part 2) enters protected mode
; to test extended memory above 1MB.
;
; Library functions require CPU 286 for shift-by-immediate and PM
; instructions (LGDT, LMSW). The inline code section at the bottom
; uses only 8086-compatible instructions.

%include "defines.inc"

; ---------------------------------------------------------------------------
section_save
; ---------------------------------------------------------------------------
section .lib ; MARK: __ .lib __
; ---------------------------------------------------------------------------

CPU 286			; enable 286 instructions for library functions


; MARK: detect_286
; Detect whether this is a 286+ CPU.
; On 8086/8088, FLAGS bits 12-15 are always set.
; On 286+ in real mode, bits 12-15 are always cleared.
;
; output:
;	ZF=0 (JNZ) if 286+ detected
;	ZF=1 (JZ)  if 8086/8088
; preserves: bx, cx, dx, si, di, bp, ds, es, ss
; destroys: ax
detect_286:
		pushf
		pop	ax			; get current FLAGS
		and	ax, 0x0FFF		; try to clear bits 12-15
		push	ax
		popf				; load modified FLAGS
		pushf
		pop	ax			; read FLAGS back
		and	ax, 0xF000		; isolate bits 12-15
		cmp	ax, 0xF000		; on 8086, all 4 bits remain set
		; ZF=1 (equal)  → 8086: bits 12-15 couldn't be cleared
		; ZF=0 (not eq) → 286+: bits 12-15 were cleared
		ret


; MARK: kbc_wait_ibf
; Wait for the 8042 keyboard controller input buffer to be empty.
; Times out after ~65K iterations to avoid hanging on non-AT systems.
;
; output:
;	ZF=1 if ready (IBF clear), ZF=0 if timeout
; preserves: bx, dx, si, di, bp, ds, es, ss
; destroys: ax, cx
kbc_wait_ibf:
		mov	cx, 0xFFFF
	.loop:
		in	al, IO_KBC_STAT		; read KBC status port (0x64)
		test	al, KBC_STAT_IBF	; input buffer full? (bit 1)
		jz	.done			; no → controller is ready
		loop	.loop			; yes → keep waiting
		or	al, 1			; force ZF=0 on timeout
	.done:
		ret


; MARK: enable_a20
; Enable the A20 gate via the 8042 keyboard controller (IBM AT method).
; Disables the keyboard interface during the operation to prevent
; interference, then re-enables it.
;
; Must only be called on AT-class systems with a KBC.
;
; preserves: bx, si, di, bp, ds, es, ss
; destroys: ax, cx, dx
enable_a20:
		; Disable keyboard interface to avoid interference
		call	kbc_wait_ibf
		mov	al, KBC_CMD_DKBD	; 0xAD - disable keyboard
		out	IO_KBC_CMD, al

		; Send "write output port" command
		call	kbc_wait_ibf
		mov	al, KBC_CMD_WROUT	; 0xD1 - write output port
		out	IO_KBC_CMD, al

		; Write output port value: A20 enabled, reset line high
		call	kbc_wait_ibf
		mov	al, KBC_OUT_A20		; 0xDF
		out	IO_KBC_DATA, al

		; Re-enable keyboard interface
		call	kbc_wait_ibf
		mov	al, KBC_CMD_EKBD	; 0xAE - enable keyboard
		out	IO_KBC_CMD, al

		call	kbc_wait_ibf		; wait for final command to settle
		ret


; MARK: verify_a20
; Verify that the A20 gate is enabled by testing for address wrap.
; Without A20, physical address 0x100000 wraps to 0x00000.
; We detect this by writing different values to 0000:0000 and FFFF:0010.
;
; output:
;	ZF=0 (JNZ) if A20 is ENABLED  (addresses are distinct)
;	ZF=1 (JZ)  if A20 is DISABLED (wrap detected)
; preserves: bx, cx, si, di, bp
; destroys: ax, dx
verify_a20:
		push	ds
		push	es

		xor	ax, ax
		mov	ds, ax			; DS = 0000
		mov	ax, 0xFFFF
		mov	es, ax			; ES = FFFF

		; Save the original byte at 0000:0000
		mov	dl, [ds:0x0000]

		; Write complementary values to the two addresses
		mov	byte [ds:0x0000], 0x00	; write 0x00 to physical 0x00000
		mov	byte [es:0x0010], 0xFF	; write 0xFF to physical 0x100000

		; Check: if A20 is disabled, FFFF:0010 wrapped to 0000:0000
		; and [ds:0x0000] will now read 0xFF instead of 0x00.
		cmp	byte [ds:0x0000], 0xFF

		; Restore the original value (MOV does not affect flags)
		mov	[ds:0x0000], dl

		; POP does not affect flags, so CMP result is preserved
		pop	es
		pop	ds
		; ZF=1 (equal,  0xFF==0xFF) → wrap occurred → A20 disabled
		; ZF=0 (not eq, 0x00!=0xFF) → no wrap       → A20 enabled
		ret


; MARK: setup_gdt
; Build a Global Descriptor Table in video RAM at row 24 (offset 3840).
; This area is below rwdata_base and above the display grid, so it
; doesn't conflict with variables, the stack, or visible screen content.
;
; GDT layout (4 entries, 32 bytes):
;   Entry 0 (SEL_NULL  = 00h): Null descriptor (required by CPU)
;   Entry 1 (SEL_CODE  = 08h): Code segment covering the ROM
;   Entry 2 (SEL_VIDEO = 10h): Data segment covering video RAM (for SS)
;   Entry 3 (SEL_TEST  = 18h): Data segment for RAM under test (variable base)
;
; Also builds the 6-byte GDTR pseudo-descriptor immediately after the GDT.
;
; input:
;	SS = video RAM segment (B000h for MDA, B800h for CGA)
; preserves: bp, si
; destroys: ax, bx, cx, dx, di, ds, es
setup_gdt:
		push	es
		push	di
		pushf
		cld

		; --- Zero the GDT + GDTR area ---
		mov	di, ss
		mov	es, di
		mov	di, gdt_vram_off		; offset 3840 in video RAM
		mov	cx, (GDT_SIZE + 6) / 2		; 19 words (32 + 6 = 38 bytes)
		xor	ax, ax
		rep	stosw

		; --- Entry 0: Null descriptor (already zeroed) ---

		; --- Entry 1: Code segment (SEL_CODE = 08h) ---
		; ROM at physical BASESEG*16 = FE00h*10h = 0FE000h
		; Limit: 1FFFh (8KB ROM)
		; Access: present, DPL 0, code, execute/read
		mov	word [ss:gdt_vram_off+8+0], 0x1FFF	; limit
		mov	word [ss:gdt_vram_off+8+2], 0xE000	; base bits 0-15
		mov	byte [ss:gdt_vram_off+8+4], 0x0F	; base bits 16-23
		mov	byte [ss:gdt_vram_off+8+5], 0x9A	; 10011010b

		; --- Entry 2: Video/SS segment (SEL_VIDEO = 10h) ---
		; Physical base: SS * 16 (0B0000h for MDA, 0B8000h for CGA)
		; Limit: 3FFFh (16KB — covers display, variables, stack, and
		; the GDT stored at offset 1000h in upper CGA VRAM)
		; Access: present, DPL 0, data, read/write
		mov	word [ss:gdt_vram_off+16+0], 0x3FFF	; limit

		; Compute physical address from SS segment value:
		;   base bits  0-15 = (SS << 4)  [lower 16 bits of SS*16]
		;   base bits 16-23 = (SS >> 12) [upper 8 bits of SS*16]
		mov	ax, ss
		mov	bx, ax				; save SS for later use
		shr	ax, 12				; AX = high byte of physical
		mov	[ss:gdt_vram_off+16+4], al	; base bits 16-23
		mov	ax, bx				; restore SS value
		shl	ax, 4				; AX = low word of physical
		mov	[ss:gdt_vram_off+16+2], ax	; base bits 0-15
		mov	byte [ss:gdt_vram_off+16+5], 0x92 ; 10010010b

		; --- Entry 3: Test segment (SEL_TEST = 18h) ---
		; Base: initially 0 (updated dynamically via pm_set_test_base)
		; Limit: 3FFFh (16KB = bytes_per_segment)
		; Access: present, DPL 0, data, read/write
		mov	word [ss:gdt_vram_off+24+0], 0x3FFF	; limit
		mov	byte [ss:gdt_vram_off+24+5], 0x92	; 10010010b

		; --- GDTR pseudo-descriptor (6 bytes) ---
		; Format: word limit, 3-byte base, 1 byte reserved (0 on 286)
		; GDT physical address = (SS * 16) + gdt_vram_off
		mov	word [ss:gdtr_vram_off+0], GDT_SIZE - 1

		mov	ax, bx				; SS value (saved earlier)
		shr	ax, 12				; high byte of seg * 16
		mov	dl, al				; save base bits 16-23
		mov	ax, bx
		shl	ax, 4				; low word of seg * 16
		add	ax, gdt_vram_off		; add offset within video RAM
		adc	dl, 0				; propagate carry if any
		mov	[ss:gdtr_vram_off+2], ax	; base bits 0-15
		mov	[ss:gdtr_vram_off+4], dl	; base bits 16-23

		popf
		pop	di
		pop	es
		ret


; MARK: pm_set_test_base
; Update the base address of the test segment descriptor (SEL_TEST).
; Call this before loading ES/DS with SEL_TEST to point at the memory
; region to be tested.
;
; input:
;	al = bits 16-23 of the 24-bit physical base address
;	dx = bits 0-15 of the 24-bit physical base address
; preserves: all registers, flags
pm_set_test_base:
		mov	[ss:gdt_vram_off+24+2], dx	; base bits 0-15
		mov	[ss:gdt_vram_off+24+4], al	; base bits 16-23
		ret


; MARK: probe_xms
; Detect how much extended memory exists above 1MB.
;
; Must be called in protected mode (after enter_pm).
; Probes at the start of each potential 512KB block (32 × 16KB
; segments).  Stops at the first block that doesn't respond,
; assuming contiguous memory.
;
; On the 286, physical addresses go up to FFFFFFh (16MB).
; Extended memory starts at 100000h (1MB), giving a maximum
; of 30 blocks of 512KB each (block 30 ends at FFFFFFh).
;
; Probe method: write 55h then AAh to the first byte, reading
; back after each write.  This catches bus float (always reads
; the same value) and dead memory.
;
; input:
;	SS = SEL_VIDEO (video RAM)
;	CPU in protected mode
; output:
;	[ss:xms_num_blocks] = number of 512KB blocks found
; preserves: bp, si, di
; destroys: ax, bx, cx, dx, ds
probe_xms:
		xor	ch, ch			; CH = block count
		mov	cl, 0x10		; CL = base address bits 16-23
						; start at 10h → physical 100000h (1MB)
	.block_loop:
		; Point the test segment at the start of this block
		mov	al, cl			; bits 16-23
		xor	dx, dx			; bits 0-15 = 0000
		call	pm_set_test_base

		; Reload DS with the updated test descriptor
		mov	ax, SEL_TEST
		mov	ds, ax

		; --- Probe: write 55h, read back ---
		mov	byte [0x0000], 0x55
		cmp	byte [0x0000], 0x55
		jne	.done			; no memory here

		; --- Probe: write AAh, read back ---
		mov	byte [0x0000], 0xAA
		cmp	byte [0x0000], 0xAA
		jne	.done			; no memory here

		; This block has working RAM
		inc	ch

		; Advance to the next 512KB block:
		; 512KB = 80000h, so bits 16-23 advance by 08h
		add	cl, xms_block_stride
		jc	.done			; wrapped past FFFFFFh (16MB)
		jmp	.block_loop

	.done:
		mov	[ss:xms_num_blocks], ch
		ret


; MARK: pm_ram_test_upwards
; PM version of ram_test_upwards.
; Iterates through 32 segments (16KB each = 512KB) within the current XMS
; block, updating the GDT test descriptor and reloading DS/ES for
; each.  startseg/endseg are PM-aware (they check xms_cur_block).
;
; input:
;	bp = march step function to call for each segment
;	[ss:xms_base_hi] = block base address bits 16-23
;	SS = SEL_VIDEO, CPU in protected mode
; preserves: bx
; destroys: ax, cx, dx, si, di, ds, es
pm_ram_test_upwards:
		push	dx
		cld

		mov	byte [ss:pm_seg_idx], 0
		mov	dl, xms_num_segments		; 32

	.seg_loop:
		mov	si, bytes_per_segment		; 0x4000
		xor	di, di				; start at offset 0

		push	dx				; save segment counter (DX destroyed by pm_set_seg_and_test)
		call	pm_set_seg_and_test
		pop	dx				; restore segment counter

		inc	byte [ss:pm_seg_idx]
		dec	dl
		jnz	.seg_loop

		dec	byte [ss:pm_seg_idx]
		pop	dx
		ret


; MARK: pm_ram_test_downwards
; PM version of ram_test_downwards.  Same as above but iterates
; segments from 39 down to 0 with STD (direction flag set).
;
; input/output: same as pm_ram_test_upwards
pm_ram_test_downwards:
		push	dx
		std

		mov	byte [ss:pm_seg_idx], xms_num_segments - 1
		mov	dl, xms_num_segments

	.seg_loop:
		mov	si, bytes_per_segment
		mov	di, si
		dec	di				; DI = last byte

		push	dx				; save segment counter (DX destroyed by pm_set_seg_and_test)
		call	pm_set_seg_and_test
		pop	dx				; restore segment counter

		dec	byte [ss:pm_seg_idx]
		dec	dl
		jnz	.seg_loop

		inc	byte [ss:pm_seg_idx]
		pop	dx
		ret


; MARK: pm_set_seg_and_test
; Helper: compute the 24-bit physical address for the current
; pm_seg_idx within the current XMS block, update the GDT test
; descriptor, reload DS/ES, and run the march step via BP.
;
; input:
;	al = test value (march pattern or ganssle byte)
;	[ss:pm_seg_idx]  = segment index 0-39
;	[ss:xms_base_hi] = block base bits 16-23
;	bp = march step function
;	si = bytes_per_segment
;	di = start offset (0 for up, si-1 for down)
; preserves: bx, si, bp
; destroys: ax, cx, dx, di, ds, es
pm_set_seg_and_test:
		; Save the caller's AL (test value for march/ganssle).
		; Address computation below clobbers AL, but the march
		; step function in BP needs the original test value.
		push	bx
		mov	bl, al			; BL = saved test value

		; --- Compute 24-bit physical base for this segment ---
		; hi  = xms_base_hi + (pm_seg_idx >> 2)
		; lo  = (pm_seg_idx & 3) << 14
		mov	al, [ss:pm_seg_idx]
		shr	al, 1
		shr	al, 1			; al = pm_seg_idx / 4
		add	al, [ss:xms_base_hi]	; al = bits 16-23

		push	ax			; save hi byte on stack
		mov	al, [ss:pm_seg_idx]
		and	al, 3
		xor	dh, dh
		mov	dl, al
		shl	dx, 14			; dx = bits 0-15 (286 imm shift)
		pop	ax			; al = bits 16-23

		call	pm_set_test_base

		; Reload DS and ES with updated test segment
		push	ax
		mov	ax, SEL_TEST
		mov	ds, ax
		mov	es, ax
		pop	ax

		; Restore test value and set up segment size
		mov	al, bl			; AL = test value
		mov	cx, si			; CX = segment size for march step

		; Display start, run step, display end
		call	startseg		; PM-aware (preserves AX)

		call	bp			; run the march step function

		call	endseg			; PM-aware
		pop	bx
		ret


; MARK: enter_pm
; Enter 286 protected mode.
;
; Preconditions:
;   - Interrupts disabled (CLI)
;   - GDT already built in video RAM (call setup_gdt first)
;   - SS = video RAM segment
;
; After return, CPU is in protected mode with:
;   CS = SEL_CODE  (ROM)
;   SS = SEL_VIDEO (video RAM, same physical memory as real-mode SS)
;   ES = SEL_VIDEO (screen funcs save/restore ES, so it must be valid)
;   DS undefined (caller must load it)
;   SP preserved
;
; preserves: bx, cx, dx, si, di, bp, sp
; destroys: ax
enter_pm:
		; Load the GDT register from the pseudo-descriptor in video RAM
		lgdt	[ss:gdtr_vram_off]

		; Switch to protected mode by setting PE bit in MSW
		smsw	ax
		or	ax, 1			; set PE (Protection Enable)
		lmsw	ax

		; Far jump to serialize the CPU and load CS with SEL_CODE.
		; The offset is the same as in real mode because the code
		; segment base in the GDT matches BASESEG << 4.
		jmp	SEL_CODE:.pm_flush
	.pm_flush:
		; Now executing in protected mode.
		; Reload SS with the video RAM descriptor so SS-relative
		; accesses (variables, stack) continue to work.
		mov	ax, SEL_VIDEO
		mov	ss, ax
		mov	es, ax			; ES = SEL_VIDEO (screen funcs push/pop es)
		; SP is unchanged — same offset into video RAM.

		ret


; MARK: exit_pm
; Leave protected mode by triggering a CPU reset.
;
; The 286 has no instruction to clear the PE bit.  We reset via
; triple fault and store the warm-return context in conventional
; RAM (DRAM at 0040:0067-006B + 0040:0072) which survives a CPU-
; only reset.  Video RAM was previously used but MAME clears it
; on any reset path, so we use the standard AT warm-boot locations.
;
; Before resetting, this routine:
;   1. Points SEL_TEST at physical 0 (via pm_set_test_base)
;   2. Writes return IP, SP, SS, and warm-boot flag to BDA in
;      conventional RAM via DS = SEL_TEST
;   3. Forces a triple fault → CPU shutdown → hardware reset
;
; The warm-return handler in cold_boot will:
;   - Check 0040:0072 for 0x1234
;   - Read IP/SP/SS from 0040:0067-006B
;   - Reinitialise DRAM refresh (PIT ch1 + DMA ch0)
;   - Clear GDT row 24 in video RAM
;   - Restore SS:SP and jump to the return IP
;
; This routine does NOT return normally.  Control resumes at the
; instruction after the CALL when cold_boot performs the warm return.
;
; preserves: (across the reset) bx, si, di via caller's stack frame
; destroys: everything (CPU reset clears all registers)
exit_pm:
		; Pop the return address into BX (still on stack from CALL)
		pop	bx			; BX = return IP
		mov	cx, sp			; CX = current SP (after pop)

		; Point SEL_TEST at physical address 0 so we can write
		; to the BIOS data area at linear 00400h-004FFh.
		xor	al, al
		xor	dx, dx
		call	pm_set_test_base

		; Load DS with the test segment (base = 0)
		mov	ax, SEL_TEST
		mov	ds, ax

		; Write warm-return context to conventional RAM.
		; The BIOS data area is at linear 00400h (segment 0040h).
		; We access it via DS base=0, so offset = linear address.
		mov	[0x0467], bx		; return IP   (0040:0067)
		mov	[0x0469], cx		; return SP   (0040:0069)
		mov	ax, [ss:pm_saved_ss]	; real-mode SS saved earlier
		mov	[0x046B], ax		; return SS   (0040:006B)
		mov	word [0x0472], WARM_FLAG_VAL ; warm-boot flag (0x1234)

		; Force a CPU reset via triple fault → shutdown.
		;
		; Load IDT with limit=0, then trigger an interrupt.
		; CPU can't find handler → #GP → #DF → triple fault →
		; shutdown.  The AT chipset converts shutdown to a CPU-
		; only reset.  Conventional RAM survives.
		xor	ax, ax
		push	ax			; IDTR: base bits 16-23
		push	ax			; IDTR: base bits 0-15
		push	ax			; IDTR: limit = 0
		mov	bp, sp
		lidt	[ss:bp]
		int	0			; → #GP → #DF → triple fault

	.hang:	hlt
		jmp	.hang


CPU 8086		; restore 8086 instruction set for inline code

; ---------------------------------------------------------------------------
section_restore ; MARK: __ restore __
; ---------------------------------------------------------------------------
; Inline code: runs in .text section from the main loop.
; Uses only 8086-compatible instructions (all 286+ code is in .lib above).
; ---------------------------------------------------------------------------

; MARK: test_xms
test_xms:
		; --- One-time initialization (first pass only) ---
		cmp	word [ss:pass_count], 1
		jne	.skip_init

		; Detect CPU type
		call	detect_286
		jnz	.is_286

		; Not a 286+: clear flags and skip XMS entirely
		mov	byte [ss:xms_have_286], 0
		mov	byte [ss:xms_have_a20], 0
		mov	byte [ss:xms_num_blocks], 0
		jmp	.init_done

	.is_286:
		; Enable the A20 gate via the keyboard controller
		call	enable_a20

		; Verify A20 is actually enabled
		call	verify_a20
		jnz	.a20_ok

		; A20 enable failed: can't access extended memory
		mov	byte [ss:xms_have_286], 0
		mov	byte [ss:xms_have_a20], 0
		mov	byte [ss:xms_num_blocks], 0
		jmp	.init_done

	.a20_ok:
		mov	byte [ss:xms_have_a20], 1

		; Build the GDT in video RAM
		call	setup_gdt

		; Enter protected mode and probe extended memory.
		; On the 286, we enter PM once and NEVER exit.  The 286
		; has no way to leave PM except a CPU reset, and MAME's
		; ibm5170 clears all RAM (DRAM and SRAM) on any reset,
		; making warm-return impossible.  Conventional 0-640K
		; tests are skipped on the 286; only XMS (1MB+) is tested.
		call	enter_pm

		; Mark that we are now in PM.  This flag gates the use of
		; PM test iterators in the per-pass setup below.  We set
		; it here (not earlier) so that a failed A20 enable won't
		; cause us to use PM iterators when we're still in real mode.
		mov	byte [ss:xms_have_286], 1

		call	probe_xms		; sets xms_num_blocks

	.init_done:

	.skip_init:
		; --- Per-pass work ---
		; On 286+, we are permanently in protected mode and skip
		; conventional RAM tests (they would require exit_pm to
		; return to real mode, which MAME can't handle).  We set
		; PM iterators for the XMS block loop only.
		;
		; On 8086, we set real-mode iterators for conventional tests.
		cmp	byte [ss:xms_have_286], 0
		jne	.skip_conventional

		; 8086 path: conventional RAM tests will run after this
		mov	word [ss:ram_fn_up], ram_test_upwards
		mov	word [ss:ram_fn_down], ram_test_downwards
		mov	byte [ss:xms_cur_block], 0
		call	scr_show_block
		jmp	.skip_conventional

	.skip_conventional:
