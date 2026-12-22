SHELL := /bin/bash
CONFIG ?= Debug
APP := build/$(CONFIG)/Bareto.app
DERIVED := build/DerivedData
SWIFT_FORMAT := xcrun swift-format
LINT_PATHS := BaretoKit/Sources BaretoKit/Tests BaretoKit/Package.swift App scripts/clt-fallback/PreviewsMacrosStub.swift
# Xcode is the supported toolchain. Without it, the build falls back to SwiftPM (see docs/adr/0001-*.md).
HAS_XCODE := $(shell xcodebuild -version >/dev/null 2>&1 && echo yes || echo no)

.PHONY: build test run stop lint format release clean signing project install

signing:
	@./scripts/setup-signing.sh

project:
	xcodegen generate --quiet

build: signing
ifeq ($(HAS_XCODE),yes)
	xcodegen generate --quiet
	xcodebuild -project Bareto.xcodeproj -scheme Bareto -configuration $(CONFIG) \
		-derivedDataPath $(DERIVED) CODE_SIGN_IDENTITY="$$(./scripts/signing-identity.sh)" \
		CODE_SIGN_ENTITLEMENTS="$$(./scripts/entitlements.sh)" build
	mkdir -p build/$(CONFIG)
	rsync -a --delete $(DERIVED)/Build/Products/$(CONFIG)/Bareto.app/ $(APP)/
else
	./scripts/clt-fallback/build.sh $(CONFIG)
endif

test:
ifeq ($(HAS_XCODE),yes)
	xcodegen generate --quiet
	xcodebuild -project Bareto.xcodeproj -scheme Bareto -derivedDataPath $(DERIVED) \
		-destination 'platform=macOS' CODE_SIGN_IDENTITY="$$(./scripts/signing-identity.sh)" test
else
	cd BaretoKit && swift test $$(../scripts/clt-fallback/flags.sh | tr '\n' ' ')
endif

stop:
	@pkill -x Bareto || true

run: build stop
	open $(APP)

lint:
	$(SWIFT_FORMAT) lint --strict --recursive $(LINT_PATHS)

format:
	$(SWIFT_FORMAT) format --in-place --recursive $(LINT_PATHS)

release:
	$(MAKE) build CONFIG=Release
	./scripts/make-dmg.sh build/Release/Bareto.app

# Puts the Release build in /Applications, replacing any copy there, and starts it.
install: release stop
	rsync -a --delete build/Release/Bareto.app/ /Applications/Bareto.app/
	open /Applications/Bareto.app

clean:
	git clean -fdX -- build BaretoKit/.build Bareto.xcodeproj
