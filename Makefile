# Whisper Snapper
#   make build  - Release build, packaged as build/WhisperSnapper-<version>.dmg
#   make run    - Debug build, then launch the app
#   make test   - unit tests
#   make clean  - remove build output and the generated Xcode project

APP_NAME    := Whisper Snapper
PROJECT     := WhisperSnapper.xcodeproj
SCHEME      := WhisperSnapper
BUILD_DIR   := build
DERIVED     := $(BUILD_DIR)/dd
VERSION     := $(shell sed -n 's/^ *MARKETING_VERSION: *"\{0,1\}\([^"]*\)"\{0,1\}/\1/p' project.yml)
DMG         := $(BUILD_DIR)/WhisperSnapper-$(VERSION).dmg
RELEASE_APP := $(DERIVED)/Build/Products/Release/$(APP_NAME).app
DEBUG_APP   := $(DERIVED)/Build/Products/Debug/$(APP_NAME).app
XCODEBUILD  := xcodebuild -project $(PROJECT) -scheme $(SCHEME) -derivedDataPath $(DERIVED)
LSREGISTER  := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

# Xcode rebuilds the files inside the .app but never updates the bundle folder's own date, and the
# Dock caches icons by that date, so it kept showing the icon from the first build. Touching the
# bundle and re-registering it makes macOS pick up the current icon.
define refresh_bundle
	touch "$(1)"
	$(LSREGISTER) -f "$(1)"
endef

.PHONY: build run test clean project icon

project: $(PROJECT)/project.pbxproj

$(PROJECT)/project.pbxproj: project.yml
	@command -v xcodegen >/dev/null || { echo "xcodegen not found: brew install xcodegen"; exit 1; }
	xcodegen generate

build: project
	$(XCODEBUILD) -configuration Release build
	$(call refresh_bundle,$(RELEASE_APP))
	@rm -rf "$(BUILD_DIR)/dmg" "$(DMG)"
	@mkdir -p "$(BUILD_DIR)/dmg"
	cp -R "$(RELEASE_APP)" "$(BUILD_DIR)/dmg/"
	ln -s /Applications "$(BUILD_DIR)/dmg/Applications"
	hdiutil create -volname "$(APP_NAME)" -srcfolder "$(BUILD_DIR)/dmg" -ov -format UDZO "$(DMG)"
	@rm -rf "$(BUILD_DIR)/dmg"
	@echo "Created $(DMG)"

run: project
	$(XCODEBUILD) -configuration Debug build
	$(call refresh_bundle,$(DEBUG_APP))
	open "$(DEBUG_APP)"

test: project
	$(XCODEBUILD) test

icon:
	swift scripts/make-icon.swift Sources/WhisperSnapper/Assets.xcassets/AppIcon.appiconset docs/logo.png

clean:
	rm -rf "$(BUILD_DIR)" "$(PROJECT)"
