SWIFTC ?= xcrun swiftc
PREFIX ?= $(HOME)/.local
export MACOSX_DEPLOYMENT_TARGET = 13.0
COMMON = -swift-version 5 -O -parse-as-library -module-cache-path .build/module-cache
SOURCES := $(wildcard Sources/*.swift)

.build/shio: $(SOURCES) Makefile
	@mkdir -p .build
	$(SWIFTC) -target $(shell uname -m)-apple-macosx$(MACOSX_DEPLOYMENT_TARGET) $(COMMON) $(SOURCES) -o $@

# One binary for Apple Silicon and Intel Macs, packaged as the installer expects.
.PHONY: dist install uninstall
dist: $(SOURCES) Makefile
	@mkdir -p .build/universal
	$(SWIFTC) -target arm64-apple-macosx$(MACOSX_DEPLOYMENT_TARGET) $(COMMON) $(SOURCES) -o .build/universal/shio-arm64
	$(SWIFTC) -target x86_64-apple-macosx$(MACOSX_DEPLOYMENT_TARGET) $(COMMON) $(SOURCES) -o .build/universal/shio-x86_64
	lipo -create .build/universal/shio-arm64 .build/universal/shio-x86_64 -output .build/universal/shio
	codesign --force --sign - .build/universal/shio
	@rm -rf dist && mkdir -p dist/shio/bin && cp .build/universal/shio dist/shio/bin/
	tar -czf dist/shio-macos.tar.gz -C dist shio
	@shasum -a 256 dist/shio-macos.tar.gz

install: .build/shio
	mkdir -p "$(PREFIX)/bin"
	cp .build/shio "$(PREFIX)/bin/shio"
	@echo "Installed: $(PREFIX)/bin/shio"

uninstall:
	rm -f "$(PREFIX)/bin/shio"
