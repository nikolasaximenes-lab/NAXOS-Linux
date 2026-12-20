# Makefile do NAXOS OS (Linux). No Windows use o build.bat.
#
# Alvos:
#   make          -> gera build/naxos.img
#   make rodar    -> abre no QEMU
#   make limpar   -> apaga build/

AS := nasm
CC := gcc
LD := ld
B  := build

# make GRAFICO=1 liga o video grafico (VBE, 32 bits)
NASMFLAGS := $(if $(GRAFICO),-dMODO_GRAFICO,)

CFLAGS := -m32 -ffreestanding -fno-pic -fno-stack-protector \
          -fno-asynchronous-unwind-tables -fno-tree-loop-distribute-patterns \
          -O1 -Wall -Wextra

.PHONY: all rodar limpar

all: $(B)/naxos.img

$(B)/mbr.bin: boot/mbr.asm boot/config.inc
	@mkdir -p $(B)
	$(AS) -f bin $< -o $@

$(B)/estagio2.bin: boot/estagio2.asm boot/config.inc
	@mkdir -p $(B)
	$(AS) $(NASMFLAGS) -f bin $< -o $@

# entrada.asm precisa ser o PRIMEIRO no link (é o primeiro código do kernel).
$(B)/entrada.o: kernel/entrada.asm
	@mkdir -p $(B)
	$(AS) -f elf32 $< -o $@

# Os demais .asm do kernel (isr.asm...) viram build/<nome>_asm.o.
ASMSRC := $(filter-out kernel/entrada.asm,$(wildcard kernel/*.asm))
AOBJ   := $(patsubst kernel/%.asm,$(B)/%_asm.o,$(ASMSRC))

$(B)/%_asm.o: kernel/%.asm
	@mkdir -p $(B)
	$(AS) -f elf32 $< -o $@

# Todo kernel/*.c vira build/*.o automaticamente.
KSRC := $(wildcard kernel/*.c)
KOBJ := $(patsubst kernel/%.c,$(B)/%.o,$(KSRC))

$(B)/%.o: kernel/%.c $(wildcard kernel/*.h)
	@mkdir -p $(B)
	$(CC) $(CFLAGS) -c $< -o $@

# O kernel é linkado no endereço 0x10000 e gravado como binário puro.
$(B)/kernel.bin: $(B)/entrada.o $(AOBJ) $(KOBJ)
	$(LD) -m elf_i386 -Ttext 0x10000 --oformat binary -o $@ $(B)/entrada.o $(AOBJ) $(KOBJ)
	@test $$(stat -c %s $@) -le 102400 || (echo "ERRO: kernel maior que 100 KB (KERNEL_SETORES)"; exit 1)

# Imagem de 1,44 MB: setor 0 = estágio 1, setor 1 = estágio 2, setor 9 = kernel.
$(B)/naxos.img: $(B)/mbr.bin $(B)/estagio2.bin $(B)/kernel.bin
	dd if=/dev/zero of=$@ bs=512 count=2880 2>/dev/null
	dd if=$(B)/mbr.bin of=$@ conv=notrunc 2>/dev/null
	dd if=$(B)/estagio2.bin of=$@ bs=512 seek=1 conv=notrunc 2>/dev/null
	dd if=$(B)/kernel.bin of=$@ bs=512 seek=9 conv=notrunc 2>/dev/null

rodar: $(B)/naxos.img
	qemu-system-i386 -drive format=raw,file=$(B)/naxos.img

limpar:
	rm -rf $(B)
