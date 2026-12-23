BIN := re
BUILD_DIR := build.noindex
APP := $(BUILD_DIR)/re.app
ICONSET := $(BUILD_DIR)/AppIcon.iconset
ICON := $(BUILD_DIR)/AppIcon.icns
INSTALL_DIR := /Applications
INSTALLED_APP := $(INSTALL_DIR)/$(notdir $(APP))
SOURCES := $(wildcard *.swift)

.PHONY: all compile test app install clean

all: compile

compile: $(BIN)

$(BIN): $(SOURCES) Makefile
	swiftc -O $(SOURCES) -o $@

test:
	mkdir -p $(BUILD_DIR)
	swiftc Unwrap.swift tests/main.swift -o $(BUILD_DIR)/tests
	$(BUILD_DIR)/tests

app: $(APP)

$(ICON): icon/make_icon.swift Makefile
	swift $< "$(ICONSET)"
	iconutil --convert icns --output "$@" "$(ICONSET)"

$(APP): $(BIN) $(ICON) Info.plist Makefile
	mkdir -p "$@/Contents/MacOS" "$@/Contents/Resources"
	cp "$(ICON)" "$@/Contents/Resources/"
	cp Info.plist "$@/Contents/Info.plist"
	cp "$(BIN)" "$@/Contents/MacOS/re"
	codesign --force --sign - "$@"
	touch "$@"

install: app
	@if [ -e "$(INSTALLED_APP)" ]; then trash "$(INSTALLED_APP)"; fi
	ditto "$(APP)" "$(INSTALLED_APP)"

clean:
	@if [ -e "$(BIN)" ]; then trash "$(BIN)"; fi
	@if [ -e "$(BUILD_DIR)" ]; then trash "$(BUILD_DIR)"; fi
