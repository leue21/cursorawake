export MACOSX_DEPLOYMENT_TARGET = 14.0
export TARGET = $(shell uname -m)-apple-macosx$(MACOSX_DEPLOYMENT_TARGET)
SWIFT = swiftc -target $(TARGET) -warnings-as-errors -module-cache-path .build/cache
APP = CursorAwake.app
SIGNING_IDENTITY ?= Apple Development
CORE = Core.swift Config.swift Shared.swift
UI = $(filter-out App/main.swift,$(wildcard App/*.swift))
APP_SOURCES = $(CORE) $(UI) App/main.swift
CLI_SOURCES = $(CORE) CLI/main.swift
TEST_SOURCES = Tests/main.swift Tests/SessionTests.swift
SOURCES = $(APP_SOURCES) CLI/main.swift $(TEST_SOURCES) Tests/UI/main.swift scripts/Icon/main.swift

.DELETE_ON_ERROR:
.PHONY: build test ui-test check format package release
build: cursorawake $(APP)/Contents/MacOS/CursorAwake

cursorawake: $(CLI_SOURCES) Makefile
	$(SWIFT) $(CLI_SOURCES) -o $@

.build/CursorAwake.icns: App/PointerMark.swift scripts/Icon/main.swift Makefile
	mkdir -p .build/CursorAwake.iconset
	$(SWIFT) App/PointerMark.swift scripts/Icon/main.swift -o .build/icon
	.build/icon .build/CursorAwake.iconset
	iconutil -c icns .build/CursorAwake.iconset -o $@

$(APP)/Contents/MacOS/CursorAwake: $(APP_SOURCES) App/Info.plist Makefile .build/CursorAwake.icns
	mkdir -p $(APP)/Contents/Resources
	cp .build/CursorAwake.icns $(APP)/Contents/Resources/
	mkdir -p $(APP)/Contents/MacOS
	cp App/Info.plist $(APP)/Contents/
	$(SWIFT) $(APP_SOURCES) -o $@
	codesign --force --sign "$(SIGNING_IDENTITY)" $(APP)

test: build
	$(SWIFT) $(CORE) $(TEST_SOURCES) -o .build/tests
	.build/tests
	sh Tests/cli.sh ./cursorawake
	plutil -lint $(APP)/Contents/Info.plist
	codesign --verify --strict $(APP)

ui-test:
	mkdir -p .build
	$(SWIFT) $(CORE) $(UI) Tests/UI/main.swift -o .build/ui-tests
	.build/ui-tests

format:
	xcrun swift-format format -i $(SOURCES)

screenshots: ui-test
	mkdir -p docs
	.build/ui-tests --screenshots

check: test ui-test
	sh Tests/control.sh
	xcrun swift-format lint --strict $(SOURCES)

package: check
	sh scripts/release.sh local

release:
	sh scripts/release.sh preflight
	$(MAKE) check
	sh scripts/release.sh release
