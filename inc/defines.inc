; code: language=nasm tabSize=8
[list -]
%ifndef DEFINES_INC
%define DEFINES_INC

; %define TURBO_ENABLED 1

BITS 16
CPU 8086

%include "macros.inc"

;-------------------------------------------------------------------------------
; I/O port information
;-------------------------------------------------------------------------------

; DMA controller 8237
IO_DMA0_ADDR	equ	0x00		; channel 0 address
IO_DMA0_COUNT	equ	0x01		; channel 0 count
IO_DMA1_ADDR	equ	0x02		; channel 1 address
IO_DMA1_COUNT	equ	0x03		; channel 1 count
IO_DMA2_ADDR	equ	0x04		; channel 2 address
IO_DMA2_COUNT	equ	0x05		; channel 2 count
IO_DMA3_ADDR	equ	0x06		; channel 3 address
IO_DMA3_COUNT	equ	0x07		; channel 3 count
IO_DMA_CMD	equ	0x08		; command register
IO_DMA_REQ	equ	0x09		; request register
IO_DMA_MASK	equ	0x0A		; mask register
IO_DMA_MODE	equ	0x0B		; mode register
IO_DMA_MSB_FF	equ	0x0C		; Clear MSB/LSB flip-flop
IO_DMA_TEMP_CLR	equ	0x0D		; Master clear temp register
IO_DMA_MASK_CLR	equ	0x0E		; Clear mask register
IO_DMA_MASK_MLT	equ	0x0F		; Multiple mask register

; Programmable Interval Timer 8253
IO_PIT_CH0	equ	0x40		; channel 0
IO_PIT_CH1	equ	0x41		; channel 1
IO_PIT_CH2	equ	0x42		; channel 2
IO_PIT_CTL	equ	0x43		; control

PIT_BCD		equ	0x01		; 1 = BCD mode, 0 = binary mode
PIT_MODE0	equ	0x00		; interrupt on terminal count
PIT_MODE1	equ	0x02		; hardware re-triggerable one-shot
PIT_MODE2	equ	0x04		; rate generator
PIT_MODE3	equ	0x06		; square wave generator
PIT_MODE4	equ	0x08		; software triggered strobe
PIT_MODE5	equ	0x0A		; hardware triggered strobe
PIT_SEL_CH0	equ	0x00		; select channel 0
PIT_SEL_CH1	equ	0x40		; select channel 1
PIT_SEL_CH2	equ	0x80		; select channel 2
PIT_READBACK	equ	0xC0		; read-back command (only on 8254, not on XT)
PIT_LATCH	equ	0x00		; latch count value
PIT_RW_MSB	equ	0x10		; read/write MSB only
PIT_RW_LSB	equ	0x20		; read/write LSB only
PIT_RW_BOTH	equ	0x30		; read/write LSB, then MSB

; Programmable Peripheral Interface 8255
IO_PPI_A	equ	0x60		; port A
IO_PPI_B	equ	0x61		; port B
IO_PPI_C	equ	0x62		; port C
IO_PPI_CTL	equ	0x63		; control

PPIB_KBREAD	equ	(1<<7)		; 0 = enable keyboard read, 1 = disable
PPIB_KBCLOCK	equ	(1<<6)		; 0 = hold kb clock low, 1 = enable clock
PPIB_IO		equ	(1<<5)		; 0 = enable I/O check, 1 = disable
PPIB_NOPARITY	equ	(1<<4)		; 0 = enable parity check, 1 = disable
PPIB_SW		equ	(1<<3)		; 0 = read sw1-4, 1 = read sw5-8
PPIB_TURBO	equ	(1<<2)		; 0 = turbo mode, 1 = normal
PPIB_SPKR	equ	(1<<1)		; 0 = speaker off, 1 = speaker on
PPIB_TIMER2	equ	(1<<0)		; 0 = timer 2 off, 1 = timer 2 on

%ifdef TURBO_ENABLED
PPIB_DEFAULT	equ	PPIB_KBREAD | PPIB_IO | PPIB_NOPARITY | PPIB_SW | PPIB_TURBO
%else
PPIB_DEFAULT	equ	PPIB_KBREAD | PPIB_IO | PPIB_NOPARITY | PPIB_SW
%endif

IO_PIC1_CMD	equ	0x20		; PIC1 command register
IO_PIC1_DATA	equ	0x21		; PIC1 data register

PIC_ICW1_ICW4	equ	0x01		; 1=ICW4 needed
PIC_ICW1_SINGLE	equ	0x02		; 1=single 8259, 0=cascaded 8259
PIC_ICW1_4VECT	equ	0x04		; 1=4-byte vectors, 0=8-byte vectors
PIC_ICW1_LTRIG	equ	0x08		; 1=level triggered, 0=edge triggered
PIC_ICW1_INIT	equ	0x10		; 1=initialize, 0=no initialization

XT_PIC1_ICW1	equ	PIC_ICW1_ICW4 | PIC_ICW1_SINGLE | PIC_ICW1_INIT
XT_PIC1_ICW2	equ	0x08		; IRQ0-7 vector offset

PIC_ICW4_86	equ	0x01		; 1=8086 mode, 0=MCS-80/85 mode
PIC_ICW4_AUTO	equ	0x02		; 1=auto EOI, 0=normal EOI
PIC_ICW4_BUF_S	equ	0x08		; buffered mode slave
PIC_ICW4_BUF_M	equ	0x0C		; buffered mode master
PIC_ICW4_SFNM	equ	0x10		; 1=special fully nested mode, 0=not special

XT_PIC1_ICW4	equ	PIC_ICW4_86 | PIC_ICW4_BUF_S

PIC_OCW2_EOI	equ	0x20		; end of interrupt
PIC_OCW2_SEOI	equ	0x60		; specific EOI (OR with IRQ number)

PIC_OCW3_RIS	equ	0x0A		; read interrupt request register
PIC_OCW3_RIR	equ	0x0B		; read interrupt in-service register

IRQ_TIMER	equ	0		; IRQ 0 = timer

; DMA controller 8237 page registers
IO_DMA_PG2	equ	0x81		; page register, channel 2
IO_DMA_PG3	equ	0x82		; page register, channel 3
IO_DMA_PG01	equ	0x83		; page register, channel 0,1

; NMI Mask Register
IO_NMI_MASK	equ	0xA0		; NMI mask register

; MDA CRT controller 6845
IO_MDA_IDX	equ	0x3B4		; index register
IO_MDA_DATA	equ	0x3B5		; data register
IO_MDA_CTL	equ	0x3B8		; control register
IO_MDA_STAT	equ	0x3BA		; status register

SEG_MDA_VRAM	equ	0xB000		; MDA video RAM segment

; CGA CRT controller 6845
IO_CGA_IDX	equ	0x3D4		; index register
IO_CGA_DATA	equ	0x3D5		; data register
IO_CGA_CTL	equ	0x3D8		; control register
IO_CGA_PAL	equ	0x3D9		; color select register
IO_CGA_STAT	equ	0x3DA		; status register

SEG_CGA_VRAM	equ	0xB800		; CGA video RAM segment

SEG_VIDEO_BIOS	equ	0xC000		; Video BIOS segment

; CMOS / Real-Time Clock (AT-class machines)
IO_CMOS_ADDR	equ	0x70		; CMOS address port (bit 7 = NMI disable)
IO_CMOS_DATA	equ	0x71		; CMOS data port
CMOS_SHUTDOWN	equ	0x0F		; Shutdown status byte index

; AT warm-boot conventional RAM locations (in segment 0040h / linear 00400h)
; These survive CPU reset because only the CPU is reset, not DRAM.
WARM_SEG	equ	0x0040		; BIOS data area segment
WARM_FLAG_OFF	equ	0x0072		; 0040:0072 = warm-boot flag (word)
WARM_FLAG_VAL	equ	0x1234		; Magic value = warm boot
WARM_IP_OFF	equ	0x0067		; 0040:0067 = return IP (word)
WARM_SP_OFF	equ	0x0069		; 0040:0069 = return SP (word)
WARM_SS_OFF	equ	0x006B		; 0040:006B = return SS (word)

; Keyboard Controller 8042 (AT-class machines, for A20 gate control)
IO_KBC_DATA	equ	0x60		; KBC data port (active low on IBM AT)
IO_KBC_STAT	equ	0x64		; KBC status register (read)
IO_KBC_CMD	equ	0x64		; KBC command register (write)

KBC_STAT_OBF	equ	0x01		; Output buffer full (data ready to read)
KBC_STAT_IBF	equ	0x02		; Input buffer full (don't write yet)

KBC_CMD_RDOUT	equ	0xD0		; Read output port
KBC_CMD_WROUT	equ	0xD1		; Write output port
KBC_CMD_DKBD	equ	0xAD		; Disable keyboard interface
KBC_CMD_EKBD	equ	0xAE		; Enable keyboard interface
KBC_OUT_A20	equ	0xDF		; Output port value: A20 enabled, reset high

; 286 Protected Mode constants
SEL_NULL	equ	0x00		; GDT entry 0: null descriptor (required)
SEL_CODE	equ	0x08		; GDT entry 1: code segment (ROM, execute/read)
SEL_VIDEO	equ	0x10		; GDT entry 2: data segment (video RAM / SS)
SEL_TEST	equ	0x18		; GDT entry 3: data segment (RAM under test)

GDT_ENTRIES	equ	4		; Number of GDT entries
GDT_SIZE	equ	GDT_ENTRIES*8	; 32 bytes

; GDT location in video RAM, above the stack.
; The stack starts at SP=rwdata_init_sp (0x1000) and grows downward,
; so offsets at 0x1000 and above are unused.  CGA has 16KB of VRAM,
; giving us plenty of room.  This keeps the GDT off-screen (the
; visible display occupies bytes 0-3999).
gdt_vram_off	equ	0x1000		; 4096: above stack, in upper CGA VRAM
gdtr_vram_off	equ	gdt_vram_off + GDT_SIZE	; 4128: GDTR pseudo-descriptor

; Protected mode warm-return magic value (kept for reference, no longer used).
PM_WARM_MAGIC	equ	0x0D0D		; legacy — replaced by WARM_FLAG_VAL

;-------------------------------------------------------------------------------
;Variables stored in unused MDA/CGA video RAM, or 4 KB at A0000.
;-------------------------------------------------------------------------------
%ifndef SHOWSTACK
%define SHOWSTACK 0
%endif

%if SHOWSTACK
rwdata_base	equ	4000-96			; Offset of unused portion of MDA/CGA video RAM
rwdata_init_sp	equ	1000h-96		; What we will set the stack pointer to.
%else
rwdata_base	equ	4000			; Offset of unused portion of MDA/CGA video RAM
rwdata_init_sp	equ	1000h			; What we will set the stack pointer to.
%endif


%endif
[list +]