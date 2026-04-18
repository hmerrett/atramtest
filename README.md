# ATRAMTEST — RAM test ROM for IBM PC/XT, AT, and Clones

Based on [XTRAMTEST](https://github.com/ki3v/xtramtest) by Dave Giller and Adrian Black.

See the original YouTube video on [Adrian's Digital Basement](https://youtube.com/@adriansdigitalbasement) ([direct video link](https://youtu.be/KcrMssDp8Mo?si=5GnlTwxYQo68uhtq))

![Screenshot](img/screenshot.png)

ATRAMTEST is a fork of XTRAMTEST that adds support for the IBM PC AT (5170) and other 286-class machines, including testing of extended memory (XMS) above 1MB using 286 protected mode.

Like the original, this is a diagnostic ROM for testing RAM by temporarily replacing the BIOS ROM in your machine with this code programmed onto an EPROM. It boots directly into the RAM testing program without requiring functioning RAM or file storage. It currently requires a CGA or MDA adapter both for reporting and for using the video RAM on these cards.

## What's different from XTRAMTEST

ATRAMTEST extends the original with the following changes:

- **IBM AT / 286 support.** On 286-class machines, the ROM detects the CPU type, enables the A20 gate via the 8042 keyboard controller, builds a Global Descriptor Table (GDT) in video RAM, and enters 286 protected mode to test extended memory above 1MB. Memory is probed in 512KB blocks starting at physical address 100000h, up to the 286's 16MB address limit.

- **Protected mode test iterators.** The existing March-U and Ganssle tests are run on each XMS block using PM-aware iterator functions that update GDT segment descriptors on the fly. The test framework uses function pointer indirection (`ram_fn_up` / `ram_fn_down`) so the same test logic works in both real mode (conventional RAM) and protected mode (extended memory).

- **Warm-return via triple fault.** The 286 has no instruction to leave protected mode. ATRAMTEST includes an `exit_pm` routine that stores return context (IP, SP, SS) in the BIOS data area at 0040:0067, sets the warm-boot flag at 0040:0072, then triggers a triple fault to reset the CPU. The cold boot handler detects the warm-boot flag, reinitialises DRAM refresh (PIT channel 1 + DMA channel 0), and jumps back to the saved return address. Note: on MAME's ibm5170, all RAM is cleared on reset, so the 286 path stays in PM permanently and skips conventional memory tests.

- **Block indicator.** A "Blk:" indicator on screen row 2 shows which memory region is currently under test — "0-640K" for conventional RAM, or the 24-bit physical base address for XMS blocks.

- **Reduced conventional grid.** The on-screen grid is reduced from 5 columns / 40 segments to 4 columns / 32 segments (512KB), since the 576K–640K labels are removed. The grid is cleared between XMS blocks so stale results don't persist.

- **AT build/run targets.** The Makefile adds `make runat` (run on ibm5170 in MAME), `make debugat`, and `make at-roms` (deinterleave a 64K ROM into even/odd byte files for the AT's 16-bit bus).

## RAM tests

The ROM performs two types of RAM test:

- The [March-U](https://www.researchgate.net/publication/3349024_March_U_A_test_for_unlinked_memory_faults) algorithm, which is a carefully arranged sequence of sequential reads and writes across the whole memory space looking for faults that result in memory corruption, even where reads/writes to one location cause corruption somewhere else in memory.  This is a common kind of RAM fault that is difficult to detect using simpler testing algorithms.

- Bit pattern and address/data bus exercise testing based on ideas published by [Jack Ganssle](https://www.ganssle.com/testingram.htm).  While just reading and writing bit patterns (the traditional `AA`, `55`, etc. values used by older RAM tests) are of limited value because of the many kinds of RAM faults they don't reliably detect, Ganssle describes in the link above how to aggressively exercise the address and data busses to attempt to expose hardware that may work under simple testing but will fail under heavier load or more challenging sequences of events.

The ROM does not currently test parity RAM or the parity checking circuit. Parity is disabled at all times.

## Using this ROM to test RAM in your PC/XT, AT, or clone

There are three ways to use this ROM to test RAM in your computer.

### Method 1: Replacing the system BIOS with the ATRAMTEST ROM

The first way of using this ROM is to pull out your system BIOS ROM chip and temporarily replace it with an EPROM programmed with one of our ROM images.

Two images are included in the Releases (see the right side of the GitHub project page): `xtramtest.8k` is an 8K binary image for burning into a 2764/2864 or equivalent 64Kbit/8Kbyte E(E)PROM, `xtramtest.32k` is a 32K image for burning into a 27256/28256 or equivalent 256Kbit/32Kbyte E(E)PROM, and `xtramtest.64k` is a 64K image suitable for the IBM AT (5170) or for burning onto a 27C512 EPROM.

**For the IBM AT (5170):** The AT uses a 16-bit data bus, so the ROM must be deinterleaved into separate even and odd byte files. Use `make at-roms` to split `xtramtest.64k` into the two ROM files (`6480090.u27` and `6480091.u47`) expected by MAME's ibm5170 driver, or by the physical hardware.

You may want to remove all other ISA cards (besides the video card) and remove all the other ROM chips from the system before running this ROM, just to eliminate any potential issues.

The Keyboard or any other peripherals are not tested or needed to run this ROM. Currently the speaker is not used either other than to beep at the beginning to signal that the ROM has started, although beep code support may be added in the future.

There are a few different ways to use this ROM, depending on your hardware. Installing this ROM is generally similar to using the SuperSoft/Landmark Diagnostic and Ruud's Diagnostic ROM for the IBM PC and PC XT. This link on minuszerodegrees.net describes the nuance of getting this running on various IBM machines:

[Supersoft/Landmark Diagnostic ROM's for IBM 5150/5155/5160/5162/5170](https://www.minuszerodegrees.net/supersoft_landmark/Supersoft%20Landmark%20ROM.htm)

When using in the system BIOS ROM socket, this ROM currently only works with IBM MDA (and compatible) cards and IBM CGA (and compatible) cards. It will not work with EGA or VGA (or compatible) cards.  EGA/VGA type cards require their own BIOS routines to initialize, which requires working RAM in the lowest bank.

I have successfully run the XTRAMTEST ROM in option ROM mode with only an EGA card installed, but your experience may vary.  See below.

#### As system BIOS replacement in the IBM PC 5150

This machine uses 2364 mask ROMs. These sockets are not compatible with 2764/2864 chips and you must use an adapter. Use an adapter that goes from 2764/2864 to the 2364 and use the `xtramtest.8k` binary available under Releases. See this link:

[IBM 5150 motherboard  -  Use of '2364 Adapter'](https://minuszerodegrees.net/5150/motherboard/IBM%205150%20motherboard%20-%20Use%20of%202364%20adapter.htm)

#### As system BIOS replacement in the IBM PC/XT 5160

This machine uses normal ROMs which are compatible with 27C256 (32KB) EPROMs. Download the `xtramtest.32k` Binary and put that onto a 27C256 EPROM and install into U18. See these links for more information:

[Ruud's diagnostic ROM fitted to the 64-256KB version of IBM 5160 motherboard](https://minuszerodegrees.net/ruuds_diagnostic_rom/5160/64-256KB.htm)
[Ruud's Diagnostic ROM fitted to the 256-640KB version of IBM 5160 motherboard](https://minuszerodegrees.net/ruuds_diagnostic_rom/5160/256-640KB.htm)

#### As system BIOS replacement in the IBM PC AT 5170

The AT uses 27C256 (32KB) EPROMs in a pair of sockets (U27 and U47) for the 16-bit data bus. The `xtramtest.64k` image must be deinterleaved into even and odd byte files. Run `make at-roms` to produce these automatically, or split manually: even bytes go to U27, odd bytes go to U47. On 286 systems, ATRAMTEST will enter protected mode to test all extended memory above 1MB in 512KB blocks.

#### As system BIOS replacement in PC/XT-class clones

These machines usually use 2764 or sometimes 27128 EPROMs. If it uses a 2764, you can use a 2864 in place of the original BIOS and flash the 8k image onto it. On machines using a 27128, you will need to load the 8k image into the 16k eprom twice before you burn the EPROM.  See also:

[Ruud's diagnostic ROM fitted to PC and XT clones](https://minuszerodegrees.net/ruuds_diagnostic_rom/clones/clones.htm)

### Method 2: Installing as an "option ROM"

The second way this ROM can be used is by installing it as an "option ROM".  The exact method of preparing a ROM chip will vary (and is currently left as an exercise for the reader, as they say), but it is the same as preparing any other option ROM such as XT-IDE.

Once the EPROM is prepared, it can be installed in any option ROM socket on the motherboard.  Depending on your BIOS, you may be able to install the option ROM in the BASIC ROM socket (which will generally be empty on clones and filled on actual IBM PC/XT computers).

Then, when booting any BIOS that supports option ROMs, the BIOS will initialize this ROM, which will install itself as a warm start handler, and when the BIOS attempts to boot the operating system, this BIOS will print a message asking you to press the T key to start RAM tests, or any other key (or just wait a few seconds) to continue booting.

If there are other boot-providing option ROMs in the system (such as XT-IDE or network cards with boot ROMs) which are loaded at higher addresses, they will be given an opportunity to boot first, and they may not permit the ATRAMTEST ROM a chance to take over, so you may have to remove other cards in order to get this ROM to run in option ROM mode.

#### Disadvantages of installing ATRAMTEST as an option ROM

Please understand that while installing as an option ROM can be convenient (the machine can either run the RAM tests or boot to DOS without swapping RAM chips), there are significant disadvantages to running it this way.

Foremost of these disadvantages is that the BIOS will run its RAM test first, and generally if it detects bad RAM, it will refuse to boot.

If you do have bad RAM in the first bank that the BIOS _doesn't_ detect, it will use low portions of RAM to perform its initializations, storing variables and its program stack there.  If any memory corruption occurs during this time, the machine may crash or misbehave in other ways, possibly preventing the RAM tests from starting or from working properly.

Additionally, not all BIOSes support option ROMs (early IBM PC and XT BIOSes did not) and we have not had universal success even with BIOSes that do support option ROMs.

The most reliable results will be obtained by replacing the system BIOS ROM with ATRAMTEST for testing.

However, if you do not have a working MDA or CGA card available, and your first bank of RAM is working well enough to initialize the option ROM, you _may_ be able to get ATRAMTEST working as an option ROM with EGA/VGA type cards.

### Method 2: Running as a program from DOS

Finally, a DOS program called `LOADXTRT.COM` is provided.  This is a very simple program that will load the ROM image into an unused section of video RAM if it can find it, then launch the ROM from there.

This is an easy way to try out the RAM test, or to run it when it is difficult or inconvenient for you to create a ROM chip from one of the provided images.

`LOADXTRT.COM` is probably the method of launching ATRAMTEST most compatible with EGA/VGA cards, as they are fully initialized by their video BIOS before the RAM test is even loaded.

#### Disadvantages of running ATRAMTEST using `LOADXTRT.COM` from DOS

The same disadvantages as running as an option ROM apply to running as a DOS program, only more so.  Your system must be fairly stable to begin with, and able to boot to DOS and load programs from some kind of storage.

As such, this is primarily useful if you have a machine that runs, but you suspect there are marginal or intermittent RAM chips.

## Memory layout of a typical PC/XT clone motherboard

See also the video linked above for further discussion on how to find the problematic RAM chips on your board.

The RAM layout of various clone machines can vary greatly, so make sure to determine if your board differs from what is shown here.

![Memory Layout](img/memory_layout.png)

## Modifying/Building the ROM

Prerequisites for building:

- Gnu Make
- [NASM](https://www.nasm.us)
- Perl (any reasonably modern version).  There are no module dependencies other than what ships with Perl.
- Python 3 (only needed for `make at-roms` to deinterleave the 64K ROM for the AT)

Just type `make` to build the ROM.  Both `nasm` and `perl` should be in your `$PATH`.

This ROM is assembled using NASM.  Tested with version NASM version 2.16.03, but any reasonably modern version should work.

As part of the option ROM image file preparation, a checksum is calculated, and this is inconvenient to do in a cross-platform way.  Currently this and a couple other housekeeping tasks are accomplished using Perl scripts.  Perl should be installed by default under Linux, Mac, or the Windows WSL Linux environment.

### Additional make targets

- `make run` — Run on IBM 5160 (PC/XT) in MAME with default 256K RAM.
- `make runat` — Run on IBM 5170 (AT/286) in MAME with default 2MB RAM.
- `make debugat` — Run on ibm5170 with MAME debugger attached.
- `make at-roms` — Deinterleave `xtramtest.64k` into even/odd ROM files for the AT's 16-bit bus (`test/roms/ibm5170/6480090.u27` and `6480091.u47`).
- `make runx` — Run under DOSBox-X (boots from 8K ROM image).
- `make runcom` — Run `LOADXTRT.COM` under DOSBox-X.
- `make romburn` — Burn `xtramtest.64k` to a W27C512 EPROM via minipro.
- `make romemu` — Load `xtramtest.32k` into an EPROM emulator.

RAM size, CPU cycles, and video mode can be overridden with environment variables, e.g. `make runat ATRAM=4M VIDEO=mda`.

Look in the `tools` directory for the scripts used to build the binaries and test under MAME emulation.

## Acknowledgements and dedication

- ATRAMTEST is based on [XTRAMTEST](https://github.com/ki3v/xtramtest) by Dave Giller and Adrian Black. See [Adrian's Digital Basement](https://youtube.com/@AdriansDigitalBasement) for the original video.

- The original ROM was made possible by starting with [Ruud's Diagnostic ROM](https://www.minuszerodegrees.net/ruuds_diagnostic_rom/clones/clones.htm), by Ruud Baltissen and modem7, at minuszerodegrees.net.  As seen above, we also rely extensively on their well-researched documentation.

- The compact initialization code is from the [Super PC/Turbo XT BIOS](https://github.com/virtualxt/pcxtbios), which is public domain.

## License

This project is currently licensed under the GNU Public License version 2.  It includes original code copyright (C) David Giller and also makes use of code that is, as far as I can tell, released to the public domain.
