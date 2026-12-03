#---------------------------------------------------------------------------------
.SUFFIXES:
#---------------------------------------------------------------------------------

ifeq ($(strip $(DEVKITPRO)),)
$(error "Please set DEVKITPRO in your environment. export DEVKITPRO=<path to>/devkitpro")
endif

TOPDIR ?= $(CURDIR)
# make SWITCH2=1 builds for the Switch 2 (kaiHEN homebrew) with the ounce-devkit's libounce
ifeq ($(SWITCH2),1)
include $(DEVKITPRO)/libounce/switch2_rules
else
include $(DEVKITPRO)/libnx/switch_rules
endif

#---------------------------------------------------------------------------------
TARGET		:=	sotn
APP_TITLE	:=	Castlevania: Symphony of the Night
APP_AUTHOR	:=	naga
APP_VERSION	:=	1.0.4
BUILD		:=	build
SOURCES		:=	source
DATA		:=	data
INCLUDES	:=	source

ifeq ($(SWITCH2),1)
TARGET		:=	sotn_nx2
BUILD		:=	build_switch2
endif

#---------------------------------------------------------------------------------
# options for code generation
#---------------------------------------------------------------------------------
ifeq ($(SWITCH2),1)
ARCH	:=	$(SWITCH2_CPU) -mtp=soft -fPIE
else
ARCH	:=	-march=armv8-a+crc+crypto -mtune=cortex-a57 -mtp=soft -fPIE
endif

CFLAGS	:=	-g -Wall -O2 -ffunction-sections \
			$(ARCH) $(DEFINES)

CFLAGS	+=	$(INCLUDE) -D__SWITCH__

CXXFLAGS	:= $(CFLAGS)

ASFLAGS	:=	-g $(ARCH)
# libGLESv1_CM and libGLESv2 (mesa) both define the common GL entry points
# (glClear, glTexImage2D, ...) -- they are thin wrappers over the same libglapi
# dispatch, so let the linker take the first definition and still pull the
# GLES1-only (glOrthof, ...) and GLES2-only (glCreateShader, ...) symbols.
LDFLAGS	=	-specs=$(LIBNX)/switch.specs -g $(ARCH) \
			-Wl,--allow-multiple-definition -Wl,-Map,$(notdir $*.map)

# libsotn.so contains the engine + a statically-linked SDL 2.0.8 (Android
# backend). We only link the host SDL2 for audio output, mesa GLES1/GLES2+EGL
# for the engine's rendering (resolved through our import table + dlopen shim),
# and zlib for the engine's inflate/deflate imports. The engine bundles its own
# Ogg/Vorbis/Theora decoders, so no media codecs are needed here.
ifneq ($(SWITCH2),1)
# Publish all EGL presentation paths, including guest import tables.
LDFLAGS += -Wl,--wrap=eglSwapBuffers,--wrap=eglGetProcAddress,--wrap=__libnx_exit
endif

LIBS	:= -lSDL2 -lGLESv1_CM -lGLESv2 -lEGL -lglapi -ldrm_nouveau \
			-lz -lnx -lm

ifeq ($(SWITCH2),1)
# Switch 2: Mesa's Switch 2 SDK (mesa-26.3.1-switch2-horizon-sdk, installed in
# portlibs/switch2 or given as SWITCH2_MESA), whose libEGL also holds the GL and
# GLES entry points, and kaiHEN's code mapping (libkaihen)
SWITCH2_MESA	?=	$(PORTLIBS_SWITCH2)
ifneq ($(MAKECMDGOALS),clean)
ifeq ($(wildcard $(SWITCH2_MESA)/lib/libmesa_egl.a),)
$(error "No Switch 2 Mesa SDK in $(SWITCH2_MESA): install mesa-26.3.1-switch2-horizon-sdk there or set SWITCH2_MESA")
endif
endif
CPPFLAGS	:=	-I$(SWITCH2_MESA)/include $(CPPFLAGS)
OVERLAY_LIBPATHS	:=	-L$(SWITCH2_MESA)/lib $(OVERLAY_LIBPATHS)
LIBS	:=	-lkaihen $(filter-out -lGLESv1_CM,$(LIBS))
LDFLAGS	+=	-Wl,--wrap=hidInitializeKeyboard,--wrap=hidInitializeMouse,--wrap=hidInitializeTouchScreen \
			-Wl,--wrap=__libnx_exit,--wrap=__nx_exit
endif

#---------------------------------------------------------------------------------
# list of directories containing libraries, this must be the top level containing
# include and lib
#---------------------------------------------------------------------------------
LIBDIRS	:= $(PORTLIBS) $(LIBNX)

#---------------------------------------------------------------------------------
# no real need to edit anything past this point unless you need to add additional
# rules for different file extensions
#---------------------------------------------------------------------------------
ifneq ($(BUILD),$(notdir $(CURDIR)))
#---------------------------------------------------------------------------------

export OUTPUT	:=	$(CURDIR)/$(TARGET)
export TOPDIR	:=	$(CURDIR)

export VPATH	:=	$(foreach dir,$(SOURCES),$(CURDIR)/$(dir)) \
			$(foreach dir,$(DATA),$(CURDIR)/$(dir))

export DEPSDIR	:=	$(CURDIR)/$(BUILD)

CFILES		:=	$(foreach dir,$(SOURCES),$(notdir $(wildcard $(dir)/*.c)))
CPPFILES	:=	$(foreach dir,$(SOURCES),$(notdir $(wildcard $(dir)/*.cpp)))
SFILES		:=	$(foreach dir,$(SOURCES),$(notdir $(wildcard $(dir)/*.s)))
BINFILES	:=	$(foreach dir,$(DATA),$(notdir $(wildcard $(dir)/*.*)))

#---------------------------------------------------------------------------------
# use CXX for linking C++ projects, CC for standard C
#---------------------------------------------------------------------------------
export LD	:=	$(CXX)

export OFILES_BIN	:=	$(addsuffix .o,$(BINFILES))
export OFILES_SRC	:=	$(CPPFILES:.cpp=.o) $(CFILES:.c=.o) $(SFILES:.s=.o)
export OFILES 	:=	$(OFILES_BIN) $(OFILES_SRC)
export HFILES_BIN	:=	$(addsuffix .h,$(subst .,_,$(BINFILES)))

export INCLUDE	:=	$(foreach dir,$(INCLUDES),-I$(CURDIR)/$(dir)) \
			$(foreach dir,$(LIBDIRS),-I$(dir)/include) \
			-I$(PORTLIBS)/include/SDL2 \
			-I$(CURDIR)/$(BUILD)

export LIBPATHS	:=	$(foreach dir,$(LIBDIRS),-L$(dir)/lib)

ifeq ($(strip $(ICON)),)
	icons := $(wildcard *.jpg)
	ifneq (,$(findstring $(TARGET).jpg,$(icons)))
		export APP_ICON := $(TOPDIR)/$(TARGET).jpg
	else
		ifneq (,$(findstring icon.jpg,$(icons)))
			export APP_ICON := $(TOPDIR)/icon.jpg
		endif
	endif
else
	export APP_ICON := $(TOPDIR)/$(ICON)
endif

ifeq ($(strip $(NO_ICON)),)
	export NROFLAGS += --icon=$(APP_ICON)
endif

ifeq ($(strip $(NO_NACP)),)
	export NROFLAGS += --nacp=$(CURDIR)/$(TARGET).nacp
endif

ifneq ($(APP_TITLEID),)
	export NACPFLAGS += --titleid=$(APP_TITLEID)
endif

ifneq ($(ROMFS),)
	export NROFLAGS += --romfsdir=$(CURDIR)/$(ROMFS)
endif

.PHONY: $(BUILD) clean all

#---------------------------------------------------------------------------------
all: $(BUILD)

$(BUILD):
	@[ -d $@ ] || mkdir -p $@
	@$(MAKE) --no-print-directory -C $(BUILD) -f $(CURDIR)/Makefile

#---------------------------------------------------------------------------------
clean:
	@echo clean ...
	@rm -fr $(BUILD) $(TARGET).nro $(TARGET).nacp $(TARGET).elf

#---------------------------------------------------------------------------------
else
.PHONY:	all

DEPENDS	:=	$(OFILES:.o=.d)

#---------------------------------------------------------------------------------
# main targets
#---------------------------------------------------------------------------------
all	:	$(OUTPUT).nro

$(OUTPUT).nro	:	$(OUTPUT).elf $(OUTPUT).nacp
$(OUTPUT).elf	:	$(OFILES)

$(OFILES_SRC)	: $(HFILES_BIN)

#---------------------------------------------------------------------------------
# you need a rule like this for each extension you use as binary data
#---------------------------------------------------------------------------------
%.bin.o	%_bin.h :	%.bin
#---------------------------------------------------------------------------------
	@echo $(notdir $<)
	@$(bin2o)

-include $(DEPENDS)

#---------------------------------------------------------------------------------------
endif
#---------------------------------------------------------------------------------------
