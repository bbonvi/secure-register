# SecureRegister Build System
# Usage: make [target]

BUNDLE_ID := com.local.SecureRegister
APP_NAME := SecureRegister.app
PROJECT := SecureRegister.xcodeproj
SCHEME := SecureRegister
BUILD_BASE := build
TCC_DB := $(HOME)/Library/Application Support/com.apple.TCC/TCC.db

# Configuration (override with: make build CONFIG=Release)
CONFIG ?= Debug
BUILD_DIR := $(BUILD_BASE)/Build/Products/$(CONFIG)
APP_PATH := $(BUILD_DIR)/$(APP_NAME)

# Distribution paths
ARCHIVE_PATH := $(BUILD_BASE)/SecureRegister.xcarchive
EXPORT_DIR := $(BUILD_BASE)/export
EXPORT_OPTIONS := ExportOptions.plist
DMG_NAME := SecureRegister.dmg
DMG_PATH := $(BUILD_BASE)/$(DMG_NAME)

# Notarization (set via environment or here)
# APPLE_ID - Your Apple ID email
# TEAM_ID - Your 10-character Team ID
# APP_PASSWORD - App-specific password (create at appleid.apple.com)

# Colors
YELLOW := \033[0;33m
GREEN := \033[0;32m
NC := \033[0m

.PHONY: build run release reset launch path open clean install help \
        archive export dmg notarize staple dist

# Default target
all: build

## build: Build debug version
build:
	@echo "$(YELLOW)🔨 Building SecureRegister ($(CONFIG))...$(NC)"
	@xcodebuild -project $(PROJECT) \
		-scheme $(SCHEME) \
		-configuration $(CONFIG) \
		-derivedDataPath $(BUILD_BASE) \
		-quiet
	@echo "$(GREEN)✓ Build complete: $(APP_PATH)$(NC)"

## run: Kill existing, reset TCC, build debug, and launch
run: kill reset build launch

## release: Build production/release version
release:
	@$(MAKE) build CONFIG=Release --no-print-directory
	@echo ""
	@echo "$(GREEN)📦 Production app ready at:$(NC)"
	@echo "   $(BUILD_BASE)/Build/Products/Release/$(APP_NAME)"

## reset: Reset TCC Accessibility permission (requires Full Disk Access)
reset:
	@echo "$(YELLOW)🔐 Resetting Accessibility permission...$(NC)"
	@sqlite3 "$(TCC_DB)" \
		"DELETE FROM access WHERE client='$(BUNDLE_ID)' AND service='kTCCServiceAccessibility';" 2>/dev/null \
		&& echo "$(GREEN)✓ TCC entry cleared$(NC)" \
		|| echo "$(YELLOW)⚠ Could not clear TCC (may need Full Disk Access for Terminal)$(NC)"

## kill: Kill running instance
kill:
	@pkill -x SecureRegister 2>/dev/null && echo "$(YELLOW)⏹ Killed existing instance$(NC)" || true

## launch: Launch the built app
launch:
	@echo "$(YELLOW)🚀 Launching SecureRegister...$(NC)"
	@open "$(APP_PATH)"

## install: Copy release build to /Applications
install: release
	@echo "$(YELLOW)📥 Installing to /Applications...$(NC)"
	@cp -R "$(BUILD_BASE)/Build/Products/Release/$(APP_NAME)" /Applications/
	@echo "$(GREEN)✓ Installed to /Applications/$(APP_NAME)$(NC)"

## path: Print path to built .app
path:
	@echo "$(APP_PATH)"

## open: Open build directory in Finder
open:
	@open "$(BUILD_DIR)" 2>/dev/null || echo "Build directory doesn't exist. Run 'make build' first."

## clean: Remove all build artifacts
clean:
	@echo "$(YELLOW)🧹 Cleaning...$(NC)"
	@rm -rf $(BUILD_BASE)/
	@xcodebuild -project $(PROJECT) -scheme $(SCHEME) clean -quiet 2>/dev/null || true
	@echo "$(GREEN)✓ Clean complete$(NC)"

# =============================================================================
# Distribution Targets (require $99 Apple Developer Program for full functionality)
# =============================================================================

## archive: Create .xcarchive for distribution
archive:
	@echo "$(YELLOW)📦 Creating archive...$(NC)"
	@xcodebuild -project $(PROJECT) \
		-scheme $(SCHEME) \
		-configuration Release \
		-archivePath $(ARCHIVE_PATH) \
		archive
	@echo "$(GREEN)✓ Archive created: $(ARCHIVE_PATH)$(NC)"

## export: Export signed app from archive (requires Developer ID)
export: archive
	@echo "$(YELLOW)📤 Exporting signed app...$(NC)"
	@xcodebuild -exportArchive \
		-archivePath $(ARCHIVE_PATH) \
		-exportPath $(EXPORT_DIR) \
		-exportOptionsPlist $(EXPORT_OPTIONS)
	@echo "$(GREEN)✓ Exported to: $(EXPORT_DIR)/$(APP_NAME)$(NC)"

## dmg: Create distributable DMG image
dmg: export
	@echo "$(YELLOW)💿 Creating DMG...$(NC)"
	@rm -f "$(DMG_PATH)"
	@hdiutil create -volname "SecureRegister" \
		-srcfolder "$(EXPORT_DIR)/$(APP_NAME)" \
		-ov -format UDZO \
		"$(DMG_PATH)"
	@echo "$(GREEN)✓ DMG created: $(DMG_PATH)$(NC)"

## notarize: Submit to Apple for notarization (requires $99 account)
notarize: dmg
	@echo "$(YELLOW)🔏 Submitting for notarization...$(NC)"
	@if [ -z "$(APPLE_ID)" ] || [ -z "$(TEAM_ID)" ] || [ -z "$(APP_PASSWORD)" ]; then \
		echo "$(YELLOW)⚠ Set environment variables: APPLE_ID, TEAM_ID, APP_PASSWORD$(NC)"; \
		echo "  export APPLE_ID='you@example.com'"; \
		echo "  export TEAM_ID='XXXXXXXXXX'"; \
		echo "  export APP_PASSWORD='xxxx-xxxx-xxxx-xxxx'"; \
		exit 1; \
	fi
	@xcrun notarytool submit "$(DMG_PATH)" \
		--apple-id "$(APPLE_ID)" \
		--team-id "$(TEAM_ID)" \
		--password "$(APP_PASSWORD)" \
		--wait
	@echo "$(GREEN)✓ Notarization complete$(NC)"

## staple: Attach notarization ticket to DMG
staple:
	@echo "$(YELLOW)📎 Stapling notarization ticket...$(NC)"
	@xcrun stapler staple "$(DMG_PATH)"
	@echo "$(GREEN)✓ Stapled: $(DMG_PATH)$(NC)"

## dist: Full distribution pipeline (archive → export → dmg → notarize → staple)
dist: notarize staple
	@echo ""
	@echo "$(GREEN)🎉 Distribution complete!$(NC)"
	@echo "   $(DMG_PATH)"
	@echo ""
	@echo "Ready to distribute. Users can install without Gatekeeper warnings."

## help: Show this help
help:
	@echo "SecureRegister Build System"
	@echo ""
	@echo "Usage: make [target]"
	@echo ""
	@echo "Development:"
	@echo "  build     Build debug version"
	@echo "  run       Kill existing, reset TCC, build debug, and launch"
	@echo "  release   Build production/release version"
	@echo "  install   Copy release build to /Applications"
	@echo "  clean     Remove all build artifacts"
	@echo ""
	@echo "Distribution (requires \$$99 Apple Developer Program):"
	@echo "  archive   Create .xcarchive for distribution"
	@echo "  export    Export signed app from archive"
	@echo "  dmg       Create distributable DMG image"
	@echo "  notarize  Submit to Apple for notarization"
	@echo "  staple    Attach notarization ticket to DMG"
	@echo "  dist      Full pipeline: archive → export → dmg → notarize → staple"
	@echo ""
	@echo "Utilities:"
	@echo "  reset     Reset TCC Accessibility permission"
	@echo "  kill      Kill running instance"
	@echo "  launch    Launch the built app"
	@echo "  path      Print path to built .app"
	@echo "  open      Open build directory in Finder"
	@echo ""
	@echo "Examples:"
	@echo "  make run                    # Dev iteration"
	@echo "  make dist                   # Full distribution build"
	@echo "  make dmg                    # Just create DMG (no notarization)"
