ifeq ($(KOS_SUBARCH),)
$(error KOS_SUBARCH is unset. Source the Naomi KOS environ.sh first)
endif
ifneq ($(KOS_SUBARCH),naomi)
$(error Wrong KOS target '$(KOS_SUBARCH)'. This target requires KOS_SUBARCH=naomi)
endif
ifeq ($(KOS_BASE),)
$(error KOS_BASE is unset. Source the Naomi KOS environ.sh first)
endif
BUILD_VERSION ?= dev
TARGET = vf3_naomi_gdrom_syscall_probe.elf
ROM = vf3_naomi_gdrom_syscall_probe-$(BUILD_VERSION).bin
NATIVE_ELF = vf3_naomi_native_bootstrap.elf
NATIVE_BIN = vf3_naomi_native_bootstrap.bin
NATIVE_PAYLOAD = vf3_naomi_native_payload.bin
NATIVE_ROM = vf3_naomi_native_bootstrap-$(BUILD_VERSION).bin
NATIVE_STAGE_ELF = vf3_naomi_native_stage_probe.elf
NATIVE_STAGE_BIN = vf3_naomi_native_stage_probe.bin
NATIVE_STAGE_ROM = vf3_naomi_native_stage_probe-$(BUILD_VERSION).bin
RENDERER_TARGET = vf3_naomi_exception_renderer_probe.elf
RENDERER_ROM = vf3_naomi_exception_renderer_probe-$(BUILD_VERSION).bin
ENTRY_TARGET = vf3_naomi_exception_entry_probe.elf
ENTRY_ROM = vf3_naomi_exception_entry_probe-$(BUILD_VERSION).bin
STACK_TARGET = vf3_naomi_exception_stack_probe.elf
STACK_ROM = vf3_naomi_exception_stack_probe-$(BUILD_VERSION).bin
CAPTURE_TARGET = vf3_naomi_exception_capture_return_probe.elf
CAPTURE_ROM = vf3_naomi_exception_capture_return_probe-$(BUILD_VERSION).bin
STACK_RENDER_TARGET = vf3_naomi_exception_stack_renderer_probe.elf
STACK_RENDER_ROM = vf3_naomi_exception_stack_renderer_probe-$(BUILD_VERSION).bin
VECTOR_TARGET = vf3_naomi_exception_vector_probe.elf
VECTOR_ROM = vf3_naomi_exception_vector_probe-$(BUILD_VERSION).bin
RTE_TARGET = vf3_naomi_exception_rte_probe.elf
RTE_ROM = vf3_naomi_exception_rte_probe-$(BUILD_VERSION).bin
COMMON_OBJS = gdrom_syscall_client.o resident_shim_blob.o syscalls.o
OBJS = main.o retail_hash.o $(COMMON_OBJS)
NAOMIBINTOOL ?= $(KOS_BASE)/utils/naomibintool/naomibintool
native-rom: $(NATIVE_ROM)
native-stage-rom: $(NATIVE_STAGE_ROM)
all: $(TARGET) $(RENDERER_TARGET) $(ENTRY_TARGET) $(STACK_TARGET) $(CAPTURE_TARGET) $(STACK_RENDER_TARGET) $(VECTOR_TARGET) $(RTE_TARGET)
rom: $(ROM) $(RENDERER_ROM) $(ENTRY_ROM) $(STACK_ROM) $(CAPTURE_ROM) $(STACK_RENDER_ROM) $(VECTOR_ROM) $(RTE_ROM)
$(NAOMIBINTOOL):
	$(MAKE) -C $(KOS_BASE)/utils/naomibintool CC=cc
SH_ELF_BIN ?= $(KOS_CC_BASE)/bin
SH_ELF_LD ?= $(SH_ELF_BIN)/sh-elf-ld
SH_ELF_OBJCOPY ?= $(SH_ELF_BIN)/sh-elf-objcopy
SH_ELF_NM ?= $(SH_ELF_BIN)/sh-elf-nm

gdrom_syscall_resident.o: gdrom_syscall.c gdrom_syscall.h vf3_asset_map.h
	kos-cc -fno-jump-tables -c gdrom_syscall.c -o $@

chainload.o: chainload.S
	kos-cc -c chainload.S -o $@

reference_handoff.o: reference_handoff.S
	kos-cc -c reference_handoff.S -o $@

exception_diag.o: exception_diag.c
	kos-cc -fno-jump-tables -c exception_diag.c -o $@

exception_entry.o: exception_entry.S
	kos-cc -c exception_entry.S -o $@

exception_stack_probe.o: exception_stack_probe.S
	kos-cc -c exception_stack_probe.S -o $@

exception_capture_return_probe.o: exception_capture_return_probe.S
	kos-cc -c exception_capture_return_probe.S -o $@

exception_stack_renderer_probe.o: exception_stack_renderer_probe.S
	kos-cc -c exception_stack_renderer_probe.S -o $@

exception_rte_entry.o: exception_rte_entry.S
	kos-cc -c exception_rte_entry.S -o $@

exception_rte_trigger.o: exception_rte_trigger.S
	kos-cc -c exception_rte_trigger.S -o $@

resident_shim.elf: gdrom_syscall_resident.o chainload.o reference_handoff.o exception_diag.o exception_entry.o exception_stack_probe.o exception_capture_return_probe.o exception_stack_renderer_probe.o exception_rte_entry.o
	$(SH_ELF_LD) -EL -e _vf3_gd_install \
		--section-start=.vf3_resident_text=0x8D000000 \
		--section-start=.vf3_resident_rodata=0x8D010000 \
		--section-start=.vf3_resident_data=0x8D020000 \
		-o $@ gdrom_syscall_resident.o chainload.o reference_handoff.o exception_diag.o exception_entry.o exception_stack_probe.o exception_capture_return_probe.o exception_stack_renderer_probe.o exception_rte_entry.o

resident_shim.bin: resident_shim.elf
	$(SH_ELF_OBJCOPY) -O binary --gap-fill=0x00 \
		--only-section=.vf3_resident_text \
		--only-section=.vf3_resident_rodata \
		--only-section=.vf3_resident_data $< $@

resident_shim_blob.o: resident_shim.bin
	$(SH_ELF_OBJCOPY) -I binary -O elf32-shl -B sh $< $@

resident_offsets.h: resident_shim.elf resident_shim.bin
	python3 ../../tools/generate_resident_offsets.py --nm $(SH_ELF_NM) --elf resident_shim.elf --bin resident_shim.bin --output $@

gdrom_syscall_client.o: gdrom_syscall_client.c resident_offsets.h
	kos-cc -c gdrom_syscall_client.c -o $@

exception_entry_probe_main.o: exception_entry_probe_main.c
	kos-cc -c exception_entry_probe_main.c -o $@

$(ENTRY_TARGET): exception_entry_probe_main.o $(COMMON_OBJS)
	kos-cc -o $(ENTRY_TARGET) exception_entry_probe_main.o $(COMMON_OBJS)

exception_stack_probe_main.o: exception_stack_probe_main.c
	kos-cc -c exception_stack_probe_main.c -o $@

$(STACK_TARGET): exception_stack_probe_main.o $(COMMON_OBJS)
	kos-cc -o $(STACK_TARGET) exception_stack_probe_main.o $(COMMON_OBJS)

exception_capture_return_probe_main.o: exception_capture_return_probe_main.c
	kos-cc -c exception_capture_return_probe_main.c -o $@

$(CAPTURE_TARGET): exception_capture_return_probe_main.o $(COMMON_OBJS)
	kos-cc -o $(CAPTURE_TARGET) exception_capture_return_probe_main.o $(COMMON_OBJS)

exception_stack_renderer_probe_main.o: exception_stack_renderer_probe_main.c
	kos-cc -c exception_stack_renderer_probe_main.c -o $@

$(STACK_RENDER_TARGET): exception_stack_renderer_probe_main.o $(COMMON_OBJS)
	kos-cc -o $(STACK_RENDER_TARGET) exception_stack_renderer_probe_main.o $(COMMON_OBJS)

exception_vector_probe_main.o: exception_vector_probe_main.c
	kos-cc -c exception_vector_probe_main.c -o $@

$(VECTOR_TARGET): exception_vector_probe_main.o $(COMMON_OBJS)
	kos-cc -o $(VECTOR_TARGET) exception_vector_probe_main.o $(COMMON_OBJS)

exception_rte_probe_main.o: exception_rte_probe_main.c
	kos-cc -c exception_rte_probe_main.c -o $@

$(RTE_TARGET): exception_rte_probe_main.o exception_rte_trigger.o $(COMMON_OBJS)
	kos-cc -o $(RTE_TARGET) exception_rte_probe_main.o exception_rte_trigger.o $(COMMON_OBJS)

renderer_probe_main.o: renderer_probe_main.c
	kos-cc -c renderer_probe_main.c -o $@


native_entry.o: native_entry.S
	kos-cc -c native_entry.S -o $@

native_enter_retail.o: native_enter_retail.S
	kos-cc -c native_enter_retail.S -o $@

native_copy_retail.o: native_copy_retail.S
	kos-cc -c native_copy_retail.S -o $@

native_icache.o: native_icache.S
	kos-cc -c native_icache.S -o $@

native_startup.o: native_startup.c gdrom_syscall.h vf3_asset_map.h retail_hash.h resident_offsets.h
	kos-cc -O2 -ffreestanding -fno-builtin -fno-stack-protector -fno-unwind-tables -fno-asynchronous-unwind-tables -fno-common -fno-jump-tables -c native_startup.c -o $@

$(NATIVE_ELF): native_entry.o native_startup.o native_enter_retail.o native_copy_retail.o native_icache.o retail_hash.o syscalls.o native_bootstrap.ld resident_shim.bin resident_offsets.h
	$(SH_ELF_LD) -EL --no-undefined -T native_bootstrap.ld -Map=native_bootstrap.map -o $@ native_entry.o native_startup.o native_enter_retail.o native_copy_retail.o native_icache.o retail_hash.o syscalls.o

$(NATIVE_BIN): $(NATIVE_ELF)
	$(SH_ELF_OBJCOPY) -O binary --gap-fill=0 $< $@

$(NATIVE_ROM): $(NATIVE_BIN) resident_shim.bin resident_offsets.h $(NAOMIBINTOOL)
	python3 ../../tools/build_naomi_native_bootstrap.py --bootstrap $(NATIVE_BIN) --resident resident_shim.bin --header vf3_asset_map.h --resident-offsets resident_offsets.h --naomibintool $(NAOMIBINTOOL) --output $@ --payload-output $(NATIVE_PAYLOAD) --version $(BUILD_VERSION) $(if $(filter 1,$(NATIVE_ALLOW_MAP_BASE_MISMATCH)),--allow-map-base-mismatch,)

native_stage_probe.o: native_stage_probe.c
	kos-cc -O2 -ffreestanding -fno-builtin -fno-stack-protector -fno-unwind-tables -fno-asynchronous-unwind-tables -fno-common -fno-jump-tables -c native_stage_probe.c -o $@

$(NATIVE_STAGE_ELF): native_entry.o native_stage_probe.o native_bootstrap.ld
	$(SH_ELF_LD) -EL --no-undefined -T native_bootstrap.ld -Map=native_stage_probe.map -o $@ native_entry.o native_stage_probe.o

$(NATIVE_STAGE_BIN): $(NATIVE_STAGE_ELF)
	$(SH_ELF_OBJCOPY) -O binary --gap-fill=0 $< $@

$(NATIVE_STAGE_ROM): $(NATIVE_STAGE_BIN) $(NAOMIBINTOOL)
	python3 ../../tools/build_naomi_native_stage_probe.py --bootstrap $(NATIVE_STAGE_BIN) --naomibintool $(NAOMIBINTOOL) --output $@ --payload-output $(NATIVE_STAGE_BIN).payload --version $(BUILD_VERSION)

retail_hash.o: retail_hash.c retail_hash.h
	kos-cc -fno-jump-tables -c retail_hash.c -o $@

$(TARGET): $(OBJS)
	kos-cc -o $(TARGET) $(OBJS)
$(RENDERER_TARGET): renderer_probe_main.o $(COMMON_OBJS)
	kos-cc -o $(RENDERER_TARGET) renderer_probe_main.o $(COMMON_OBJS)
$(ROM): $(TARGET) $(NAOMIBINTOOL)
	$(NAOMIBINTOOL) build $(ROM) -d "CDMN" -t "VF3 GD $(BUILD_VERSION)" -e $(TARGET)
$(RENDERER_ROM): $(RENDERER_TARGET) $(NAOMIBINTOOL)
	$(NAOMIBINTOOL) build $(RENDERER_ROM) -d "CDMN" -t "VF3 RENDER $(BUILD_VERSION)" -e $(RENDERER_TARGET)
$(ENTRY_ROM): $(ENTRY_TARGET) $(NAOMIBINTOOL)
	$(NAOMIBINTOOL) build $(ENTRY_ROM) -d "CDMN" -t "VF3 ENTRY $(BUILD_VERSION)" -e $(ENTRY_TARGET)
$(STACK_ROM): $(STACK_TARGET) $(NAOMIBINTOOL)
	$(NAOMIBINTOOL) build $(STACK_ROM) -d "CDMN" -t "VF3 STACK $(BUILD_VERSION)" -e $(STACK_TARGET)
$(CAPTURE_ROM): $(CAPTURE_TARGET) $(NAOMIBINTOOL)
	$(NAOMIBINTOOL) build $(CAPTURE_ROM) -d "CDMN" -t "VF3 CAPTURE $(BUILD_VERSION)" -e $(CAPTURE_TARGET)
$(STACK_RENDER_ROM): $(STACK_RENDER_TARGET) $(NAOMIBINTOOL)
	$(NAOMIBINTOOL) build $(STACK_RENDER_ROM) -d "CDMN" -t "VF3 STRNDR $(BUILD_VERSION)" -e $(STACK_RENDER_TARGET)
$(VECTOR_ROM): $(VECTOR_TARGET) $(NAOMIBINTOOL)
	$(NAOMIBINTOOL) build $(VECTOR_ROM) -d "CDMN" -t "VF3 VECTOR $(BUILD_VERSION)" -e $(VECTOR_TARGET)
$(RTE_ROM): $(RTE_TARGET) $(NAOMIBINTOOL)
	$(NAOMIBINTOOL) build $(RTE_ROM) -d "CDMN" -t "VF3 RTE $(BUILD_VERSION)" -e $(RTE_TARGET)
include $(KOS_BASE)/Makefile.rules
CFLAGS += -fno-jump-tables

clean:
	-rm -f $(TARGET) $(ROM) $(RENDERER_TARGET) $(RENDERER_ROM) $(ENTRY_TARGET) $(ENTRY_ROM) $(STACK_TARGET) $(STACK_ROM) $(CAPTURE_TARGET) $(CAPTURE_ROM) $(STACK_RENDER_TARGET) $(STACK_RENDER_ROM) $(VECTOR_TARGET) $(VECTOR_ROM) $(RTE_TARGET) $(RTE_ROM) exception_rte_probe_main.o exception_rte_trigger.o exception_vector_probe_main.o exception_stack_renderer_probe_main.o exception_capture_return_probe_main.o exception_entry_probe_main.o exception_stack_probe_main.o renderer_probe_main.o $(OBJS) retail_hash.o gdrom_syscall_resident.o chainload.o resident_shim.elf resident_shim.bin resident_offsets.h reference_handoff.o exception_diag.o native_entry.o native_startup.o native_enter_retail.o native_copy_retail.o native_icache.o $(NATIVE_ELF) $(NATIVE_BIN) $(NATIVE_PAYLOAD) $(NATIVE_ROM) $(NATIVE_STAGE_ELF) $(NATIVE_STAGE_BIN) $(NATIVE_STAGE_ROM) $(NATIVE_STAGE_BIN).payload native_stage_probe.o native_stage_probe.map native_bootstrap.map exception_entry.o exception_stack_probe.o exception_capture_return_probe.o exception_stack_renderer_probe.o
.PHONY: all rom native-rom clean
