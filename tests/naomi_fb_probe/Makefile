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
TARGET = vf3_naomi_fb_probe.elf
ROM = vf3_naomi_fb_probe-$(BUILD_VERSION).bin
RAW_TARGET = vf3_naomi_raw_video_probe.elf
RAW_ROM = vf3_naomi_raw_video_probe-$(BUILD_VERSION).bin
all: $(TARGET)
rom: $(ROM)
raw-rom: $(RAW_ROM)
$(TARGET): main.c
	kos-cc -O2 -Wall -Wextra -o $@ $<
$(ROM): $(TARGET)
	$(KOS_BASE)/utils/naomibintool/naomibintool build $@ -d "CDMN" -t "VF3 FB $(BUILD_VERSION)" -e $(TARGET)
$(RAW_TARGET): raw_video_probe.c raw_video_probe.S
	kos-cc -c raw_video_probe.S -o vf3_naomi_raw_video_probe_entry.o
	kos-cc -O2 -Wall -Wextra -o $@ raw_video_probe.c vf3_naomi_raw_video_probe_entry.o
$(RAW_ROM): $(RAW_TARGET)
	$(KOS_BASE)/utils/naomibintool/naomibintool build $@ -d "CDMN" -t "VF3 RAW $(BUILD_VERSION)" -e $(RAW_TARGET)
include $(KOS_BASE)/Makefile.rules
clean:
	-rm -f $(TARGET) $(ROM) $(RAW_TARGET) $(RAW_ROM) vf3_naomi_raw_video_probe_entry.o
.PHONY: all rom raw-rom clean
