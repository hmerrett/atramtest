; --- refresh time delay ---
%define REFRESH_DELAY 5

; ************************************************************************************************
%include "defines.inc"
 
[map all atramtest.map]

; START		equ	0E000h
; RESET		equ	0FFF0h
; BASESEG		equ	0F000h

; section .romdata	start=START align=1
; section .lib		follows=.romdata align=1
; section .text		follows=.lib align=1
; section .resetvec 	start=RESET align=1

START		equ	00000h
RESET		equ	01FF0h
BASESEG		equ	0FE00h

section .text		start=START align=1
section .lib		follows=.text align=1
section .romdata	follows=.lib align=1
section .resetvec 	start=RESET align=1


; .rwdata section in the unused portion of MDA/CGA video RAM, starting at 4000 DECIMAL - 96 bytes.
; variables at the bottom, stack at the top.
section .rwdata		start=rwdata_base align=1 nobits
rwdata_start:

; %define num_segments 8
%define first_segment 0
%define num_segments 40
%define bytes_per_segment 0x4000

; XMS block geometry (used only by PM test iterators)
; 512KB blocks = 32 segments × 16KB, stride = 8 × 64KB in bits 16-23
%define xms_num_segments 32
%define xms_block_stride 0x08

; ---------------------------------------------------------------------------
section .rwdata ; MARK: __ .rwdata __
; ---------------------------------------------------------------------------
;Variables stored in unused MDA/CGA video RAM, or 4 KB at A0000.
; ---------------------------------------------------------------------------
	pass_count	dw	?			; The number of passes completed. Incremented by 1 each time a pass is completed.

	do_not_use	equ	rwdata_base+38		; Do not use this location. It caused a problem if a Mini G7 video card was used.

; ---------------------------------------------------------------------------
section .romdata ; MARK: __ .romdata __

; title_attr	equ	1Fh
title_attr	equ	0Fh
; title_attr	equ	71h
subtitle_attr	equ	07h
byline_attr	equ	02h

%defstr VERSION_STRING VERSION

title_text: ; attr, x, y, text, 0 (terminate with 0 for attr)
			db 	title_attr,   1,  1
	title_only:	db	"ATRAMTEST ", 0
			db	subtitle_attr, 11, 1
			db	VERSION_STRING, " (", __DATE__, ")", 0
			db	byline_attr,  0,  3, "based on XTRAMTEST by Dave Giller and Adrian Black", 0
			db	0

; ---------------------------------------------------------------------------
section .lib ; MARK: __ .lib __
; ---------------------------------------------------------------------------

; procedures to include in the ROM
; %include "delay.asm"
%include "screen.asm"
%include "ram_common.asm"
%include "ram_marchu_nostack.asm"

; ---------------------------------------------------------------------------
section .text ; MARK: __ .text __
; ---------------------------------------------------------------------------

%include "option_rom.asm"

; ************************************************************************************************
; Initialization modules
%include "010_cold_boot.inc"
%include "030_video.inc"

atramtest_start:
		%include "050_beep.inc"
		%include "060_vram.inc"

		call	scr_clear
		call 	draw_screen

		; Disable maskable interrupts, and set the direction flag to increment.
		cli
		cld

atramtest_loop:
		add	word [ss:pass_count], 1		; Increment the pass count.

		%include "ram_xms.asm"
		%include "ram_marchu.asm"
		%include "ram_ganssle.asm"

		; --- XMS block testing (extended memory above 1MB) ---
		; On 286, we are already in PM from test_xms init.
		; No need to enter/exit PM — we stay in PM permanently.
		cmp	byte [ss:xms_num_blocks], 0
		je	.no_xms_blocks

		; Set PM test iterators for XMS block testing
		mov	word [ss:ram_fn_up], pm_ram_test_upwards
		mov	word [ss:ram_fn_down], pm_ram_test_downwards

		mov	byte [ss:xms_cur_block], 1

	.xms_block_loop:
		; Compute block base address:
		; Block N starts at physical (0x10 + (N-1)*stride) << 16
		mov	al, [ss:xms_cur_block]
		dec	al			; 0-based
		mov	ah, xms_block_stride
		mul	ah			; AX = (block-1) * stride
		add	al, 0x10		; AL = base bits 16-23
		mov	[ss:xms_base_hi], al
		mov	word [ss:xms_base_lo], 0

		; Update block indicator and clear stale grid results
		call	scr_show_block
		call	scr_clear_grid

		; Run March-U on this block
		mov	byte [ss:test_offset], 0
		call	marchu

		; Run Ganssle bus exercise on this block
		mov	byte [ss:test_offset], 4
		call	ram_test_ganssle

		; Next block
		mov	al, [ss:xms_cur_block]
		cmp	al, [ss:xms_num_blocks]
		jae	.xms_blocks_done	; if cur >= count, done
		inc	byte [ss:xms_cur_block]
		jmp	.xms_block_loop

	.xms_blocks_done:

	.no_xms_blocks:

		jmp	atramtest_loop


; MARK: scr_clear_grid
; Clear the grid result cells for all segments and both test columns.
; Writes " -- " at each grid position so startseg reads DH=0 on the
; next pass.  Call this when switching to a new XMS block so stale
; error indicators from the previous block don't persist.
;
; preserves: all registers
scr_clear_grid:
		push	ax
		push	cx
		push	ds

		mov	ax, cs
		mov	ds, ax			; DS = CS (safe selector in PM)

		; --- Clear EM column (test_offset = 0) ---
		mov	byte [ss:test_offset], 0
		call	.clear_column

		; --- Clear EB column (test_offset = 4) ---
		mov	byte [ss:test_offset], 4
		call	.clear_column

		pop	ds
		pop	cx
		pop	ax
		ret

	.clear_column:
		xor	cl, cl			; segment index

	.cloop:	push	cx
		mov	al, cl
		shl	al, 1
		shl	al, 1			; al = seg * 4 (grid address)
		call	scr_goto_seg

		mov	[ss:scrAttr], byte scr_ok_attr
		mov	al, ' '
		call	scr_putc		; overwrite left arrow
		mov	al, '-'
		call	scr_putc		; dash
		call	scr_putc		; dash
		mov	al, ' '
		call	scr_putc		; overwrite right arrow

		pop	cx
		inc	cl
		cmp	cl, xms_num_segments
		jb	.cloop
		ret


;------------------------------------------------------------------------------
; Power-On Entry Point
;------------------------------------------------------------------------------
section .resetvec ; MARK: __ .resetvec __
; ---------------------------------------------------------------------------
PowerOn:	jmp	BASESEG:cold_boot	; CS will be 0F000h
 
S_FFF5:		db __DATE__		; Assembled date (YYYY-MM-DD)
		db 0			; space for checksum byte


section .rwdata
rwdata_end: