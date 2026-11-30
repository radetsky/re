BIN := redit
APP := build.noindex/redit.app
INSTALL_DIR := /Applications
INSTALLED_APP := $(INSTALL_DIR)/$(notdir $(APP))
SOURCES := $(wildcard *.swift)

.PHONY: all compile app install clean

all: compile

compile: $(BIN)

$(BIN): $(SOURCES) Makefile
	swiftc -O $(SOURCES) -o $@

app: $(APP)

$(APP): $(BIN) Info.plist Makefile
	mkdir -p "$@/Contents/MacOS"
	cp Info.plist "$@/Contents/Info.plist"
	cp "$(BIN)" "$@/Contents/MacOS/redit"
	codesign --force --sign - "$@"
	touch "$@"

install: app
	@if [ -e "$(INSTALLED_APP)" ]; then trash "$(INSTALLED_APP)"; fi
	ditto "$(APP)" "$(INSTALLED_APP)"

clean:
	@if [ -e "$(BIN)" ]; then trash "$(BIN)"; fi
	@if [ -e "$(APP)" ]; then trash "$(APP)"; fi
