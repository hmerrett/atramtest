TARGET := xtramtest
ROMS = $(TARGET).8k $(TARGET).32k $(TARGET).64k

.DEFAULT: all
all: $(TARGET).bin $(ROMS) loadxtrt.com

loadxtrt.com: xtramtest.bin

# create a user name to indicate who compiled this
USER_ID := $(shell gh api user -q ".login" 2>/dev/null || git config --get user.email 2>/dev/null || echo local_user)

# get a branch name if it is not main or master
BRANCH := $(shell git rev-parse --abbrev-ref HEAD 2>/dev/null || echo local)
ifeq ($(BRANCH),main)
BRANCH :=
endif
ifeq ($(BRANCH),master)
BRANCH :=
endif
ifneq ($(BRANCH),)
BRANCH := $(BRANCH)/
endif

# create a version string, including branch if it is not main or master
ifndef VERSION
VERSION := $(BRANCH)$(shell git describe --tags --always --dirty=+ --broken=-XX 2>/dev/null || echo local)
endif
ifeq ($(VERSION),)
VERSION := local
endif

# print the version string if this is not a make restart
$(if $(MAKE_RESTARTS),,$(info -- $(TARGET) $(VERSION) -- $(USER_ID) --))


# functions to create define options for nasm
defined = $(findstring undefined,$(origin $(1)))
DEFLIST = VERSION SHOWSTACK
# export $(DEFLIST)
VARDEF = $(if $(call defined,$(1)),,-d$(1)$(if $(value $(1)),="$(value $(1))"))

DEFS := $(foreach var,$(DEFLIST),$(call VARDEF,$(var)))


INC := -iinc

vpath % inc

SRC := $(TARGET).asm

NASM := nasm
DOSBOXX := dosbox-x
MAME := mame
SHASUM := shasum

RAM = 256
CYCLES = 4000
VIDEO = cga
export RAM VIDEO BREAK FLAGS

%.com: %.asm %.dep Makefile
	$(NASM) $(INC) -f bin -o $@ -l $(@:%.com=%.lst) -Lm $(DEFS) $<
	$(info )
	@if [ -f $(@:%.com=%.map) ]; then tools/size $(@:%.com=%.map); fi
	@$(SHASUM) $@

%.bin: %.asm %.dep Makefile
	$(NASM) $(INC) -f bin -o $@ -l $(@:%.bin=%.lst) -Lm $(DEFS) $<
	$(info )
	@tools/size $(@:%.bin=%.map)
	@$(SHASUM) $@



%.8k: %.bin
	@tools/makerom $@
	@$(SHASUM) $@

%.32k: %.bin
	@tools/makerom $@
	@$(SHASUM) $@

%.64k: %.bin
	@tools/makerom $@
	@$(SHASUM) $@


# $(ROMS): $(TARGET).bin
# 	tools/makerom $(ROMS)
# 	@echo
# 	@$(SHASUM) $^ $(ROMS)
# 	@echo

tidy:
	rm -f $(ROMS) $(TARGET).bin $(TARGET).lst $(TARGET).map $(TARGET).debug loadxtrt.com loadxtrt.lst loadxtrt.map

clean: tidy
	rm -f $(TARGET).dep

%.dep: %.asm
	$(NASM) $(INC) -M -MF $@ -MT $@ $< 


%.map: %.bin
	@true

%.debug: %.map
	tools/make_debugscript $< > $@

debug: DEBUG = -debug
debug: $(TARGET).debug run

run: all
	$(MAME) ibm5160 -inipath ./test -isa1 $(VIDEO) -ramsize $(RAM)K $(DEBUG) $(FLAGS)

# Run on IBM 5170 (AT/286).  Default 2MB RAM.
# Requires deinterleaved ROMs in test/roms/ibm5170/ — run 'make at-roms' first.
ATRAM = 2M
runat: DEBUG_AT = $(if $(DEBUG),-debug)
runat: all
	$(MAME) ibm5170 -inipath ./test -isa1 $(VIDEO) -ramsize $(ATRAM) $(DEBUG_AT) $(FLAGS)

debugat: DEBUG = -debug
debugat: $(TARGET).debug runat

# Create deinterleaved ROM files for ibm5170 from xtramtest.64k
at-roms: $(TARGET).64k
	@echo "Deinterleaving $(TARGET).64k for ibm5170 (16-bit bus)..."
	@python3 -c "\
	data = open('$(TARGET).64k','rb').read(); \
	open('test/roms/ibm5170/6480090.u27','wb').write(bytes(data[i] for i in range(0,len(data),2))); \
	open('test/roms/ibm5170/6480091.u47','wb').write(bytes(data[i] for i in range(1,len(data),2))); \
	print(f'  u27 (even): {len(data)//2} bytes'); \
	print(f'  u47 (odd):  {len(data)//2} bytes')"
	@$(SHASUM) test/roms/ibm5170/6480090.u27 test/roms/ibm5170/6480091.u47

runx: all
	$(DOSBOXX) -conf test/dosbox-x.conf --set "dosbox memsizekb=$(RAM)" --set "cpu cycles=$(CYCLES)" -machine $(VIDEO) $(FLAGS) -c "boot --bios b:xtramtest.8k" 2>/dev/null

runcom: all
	$(DOSBOXX) -conf test/dosbox-x.conf --set "dosbox memsizekb=$(RAM)" --set "cpu cycles=$(CYCLES)" -machine $(VIDEO) $(FLAGS) -c "b:loadxtrt.com"  2>/dev/null


romburn: all
	minipro -p 'W27C512@DIP28' -w $(TARGET).64k

romemu: all
	eprom -mem 27256 $(TARGET).32k


.PHONY: all binaries clean run runat debugat at-roms romburn romemu version debug deps
.NOTINTERMEDIATE:

# all: version $(ROMS)

deps: $(TARGET).dep
-include $(TARGET).dep