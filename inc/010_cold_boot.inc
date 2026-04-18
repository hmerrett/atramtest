; code: language=nasm tabSize=8
%include "defines.inc"

; From Super PC/Turbo XT BIOS


cold_boot:
		cld

	; -----------------------------------------------------------------
	; Warm-return check: detect if we are returning from a PM reset.
	; We use the standard AT warm-boot convention: word 0x1234 at
	; 0040:0072 in conventional RAM (DRAM survives a CPU-only reset
	; as long as we reinitialise DRAM refresh promptly).
	;
	; IMPORTANT: DRAM refresh is NOT running yet!  We must reinit
	; PIT ch1 + DMA ch0 BEFORE touching conventional RAM, or the
	; read may return garbage due to charge decay.  The refresh
	; init uses only I/O ports (no RAM access), so it is safe to
	; do first.
	; -----------------------------------------------------------------
	.pm_warm_check:
		; --- Reinitialise DRAM refresh immediately ---
		; PIT channel 1 → DMA channel 0 auto-init dummy reads
		; This must happen within ~2 ms of CPU reset to be safe.
		mov	al, 01010100b		; PIT: chan 1, LSB only, mode 2
		out	IO_PIT_CTL, al
		mov	al, 12h			; Reload value 12h
		out	IO_PIT_CH1, al
		mov	al, 01000000b		; Latch counter in chan 1
		out	IO_PIT_CTL, al
		xor	al, al			; DMA page registers = 0
		out	IO_DMA_PG2, al
		out	IO_DMA_PG3, al
		out	IO_DMA_PG01, al
		out	IO_DMA_TEMP_CLR, al	; Master clear (stop DMA)
		mov	al, 01011000b		; DMA ch0: auto-init read
		out	IO_DMA_MODE, al
		mov	al, 0FFh		; Refresh byte count
		out	IO_DMA0_COUNT, al
		out	IO_DMA0_COUNT, al
		xor	al, al
		out	IO_DMA_CMD, al		; Enable DMA controller
		out	IO_DMA_MASK, al		; Unmask ch0 (0 = ch0, bit2=0 = clear mask)

		; --- Now safe to read conventional RAM ---
		mov	ax, WARM_SEG		; 0040h
		mov	ds, ax
		cmp	word [WARM_FLAG_OFF], WARM_FLAG_VAL  ; [0040:0072] == 0x1234?
		je	.pm_warm_return
		jmp	.normal_boot

	.pm_warm_return:
		; Clear the sentinel immediately so a spurious reset won't
		; loop back here.
		mov	word [WARM_FLAG_OFF], 0

		; Read return context from the BDA (DS = 0040h).
		mov	bx, [WARM_IP_OFF]	; BX = return IP   (0040:0067)
		mov	cx, [WARM_SP_OFF]	; CX = return SP   (0040:0069)
		mov	dx, [WARM_SS_OFF]	; DX = return SS   (0040:006B)

		; Restore SS:SP from saved values.
		mov	ss, dx
		mov	sp, cx

		; Disable NMI (same as normal boot path)
		xor	al, al
		out	IO_NMI_MASK, al

		; Clear GDT display artifacts from row 24.
		; SS now points to the video segment again, so we can
		; write directly.
		mov	di, ss
		mov	es, di
		mov	di, gdt_vram_off
		mov	ax, 0720h		; space + normal attribute
		mov	cx, (GDT_SIZE + 6 + 1) / 2
		cld
		rep	stosw

		; Jump to the saved continuation address.
		; The caller's stack frame (pushed regs etc.) is intact
		; because video RAM (SRAM) is not affected by CPU reset,
		; and conventional RAM was preserved by the early refresh
		; reinitialisation above.
		jmp	bx

	.normal_boot:
	; -----------------------------------------------------------------
	; Normal cold boot continues below.
	; -----------------------------------------------------------------
	.nmi:
		xor	ax, ax				; Prepare to initialize
		out	IO_NMI_MASK, al			;   no NMI interrupts
	.ppi:
		mov	al, 10011001b			; Program 8255 PIA chip
		out	IO_PPI_CTL, al 			;   Ports A & C, inputs
		mov	al, PPIB_DEFAULT		; Setup PPI port B configuration (parity, turbo, etc)
		out	IO_PPI_B, al 			;   on main board
	.pit1:
		mov	al, 01010100b			; IC 8253 inits memory refresh
		out	IO_PIT_CTL, al 			;   chan 1 pulses IC 8237 to
		mov	al, 12h 			;   DMA every 12h clock ticks
		out	IO_PIT_CH1, al 			;   64K done in 1 millisecond
		mov	al, 01000000b			; Latch value 12h in 8253 clock
		out	IO_PIT_CTL, al 			;   chip channel 1 counter
	.dmac:
		mov	al, 0				; Do some initialization
		out	IO_DMA_PG2, al 			;   DMA page reg, chan 2
		out	IO_DMA_PG3, al 			;   DMA page reg, chan 3
		out	IO_DMA_PG01, al 		;   DMA page reg, chan 0,1
		out	IO_DMA_TEMP_CLR, al 		; Stop DMA on 8237 chip
		mov	al, 01011000b			; Refresh auto-init dummy read
		out	IO_DMA_MODE, al 		;   on channel 0 of DMA chip
		mov	al, 01000001b			; Block verify
		out	IO_DMA_MODE, al 		;   on channel 1 of DMA chip
		mov	al, 01000010b			; Block verify
		out	IO_DMA_MODE, al 		;   on channel 2 of DMA chip
		mov	al, 01000011b			; Block verify
		out	IO_DMA_MODE, al 		;   on channel 3 of DMA chip
		mov	al, 0FFh			; Refresh byte count
		out	IO_DMA0_COUNT, al		;   send lo order
		out	IO_DMA0_COUNT, al		;   send hi order
		inc	ax				; Initialize 8237 command reg
		out	IO_DMA_CMD, al			;   with zero
		out	IO_DMA_MASK, al 		; Enable DMA on all channels
	.pit2:
		mov	al, 00110110b			; Set up 8253 timer chip
		out	IO_PIT_CTL, al 			;   chan 0 is time of day
		mov	al, 0				; Request a divide by
		out	IO_PIT_CH0, al 			;   65536 decimal
		out	IO_PIT_CH0, al 			;   0000h or 18.2 tick/sec
	.expansion:
		mov	dx, 213h			; Expansion unit port
		inc	ax				;   enable it
		out	dx, al				;   do the enable
	.pic:
		mov	al, XT_PIC1_ICW1		; ICW1
		out	IO_PIC1_CMD, al			; goes to 0x20
		nop
		mov	al, XT_PIC1_ICW2		; ICW2: IRQ0-7 vector offset is 8, so vectors start at 0:20h
		out	IO_PIC1_DATA, al			; goes to 0x21 (there is no ICW3 for single 8259)
		nop
		mov	al, XT_PIC1_ICW4		; ICW4: buffered mode slave, x86 mode
		out	IO_PIC1_DATA, al			; goes to 0x21
		nop

		mov	al, 0xFF			; OCW1 mask all interrupts
		out	IO_PIC1_DATA, al
		nop
