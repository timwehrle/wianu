PROJECT ?= Wianu.xcodeproj
SCHEME ?= Wianu
CONFIGURATION ?= Debug
DESTINATION ?= platform=macOS
DERIVED_DATA ?= DerivedData

XCODEBUILD = xcodebuild -project "$(PROJECT)" -scheme "$(SCHEME)" \
	-configuration "$(CONFIGURATION)" -destination "$(DESTINATION)" \
	-derivedDataPath "$(DERIVED_DATA)" CODE_SIGNING_ALLOWED=NO
JS_SCRIPTS = Wianu/Features/Browser/Scripts Wianu/Features/ContinueWatching/Scripts
JS_CONFIG = prettier.config.mjs eslint.config.mjs package.json pnpm-workspace.yaml
PRETTIER = node_modules/.bin/prettier --config prettier.config.mjs
ESLINT = node_modules/.bin/eslint
SWIFTFORMAT_VERSION := 0.64.8
SWIFTFORMAT_SHA256 := 0e72c4bbd35c795723fcb1d9baf672eecac1a9569fed1bd8afc2f79f0c0ce67b
SWIFTFORMAT := DerivedData/tools/swiftformat-$(SWIFTFORMAT_VERSION)/swiftformat

.DEFAULT_GOAL := help
.PHONY: help build test format lint check clean js-check swift-format-check

help: ## Show available commands
	@awk 'BEGIN {FS = ":.*## "; printf "Usage: make <target>\n\nTargets:\n"} /^[a-zA-Z0-9_-]+:.*## / {printf "  %-10s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

build: ## Build the app without code signing
	$(XCODEBUILD) build

test: ## Run the test suite
	$(XCODEBUILD) test

$(SWIFTFORMAT):
	mkdir -p "$(@D)"
	curl -fsSL --retry 3 "https://github.com/nicklockwood/SwiftFormat/releases/download/$(SWIFTFORMAT_VERSION)/swiftformat.zip" -o "$@.zip"
	echo "$(SWIFTFORMAT_SHA256)  $@.zip" | shasum -a 256 -c -
	unzip -oq "$@.zip" swiftformat -d "$(@D)"

format: $(SWIFTFORMAT) ## Format Swift and JavaScript
	$(ESLINT) --fix $(JS_SCRIPTS)
	$(PRETTIER) --write $(JS_SCRIPTS) $(JS_CONFIG)
	$(SWIFTFORMAT) .

js-check:
	$(PRETTIER) --check $(JS_SCRIPTS) $(JS_CONFIG)
	$(ESLINT) --max-warnings 0 $(JS_SCRIPTS)

swift-format-check: $(SWIFTFORMAT)
	$(SWIFTFORMAT) . --lint $(if $(GITHUB_ACTIONS),--reporter github-actions-log)

lint: js-check swift-format-check ## Check formatting and lint Swift and JavaScript
	swiftlint lint --strict

check: lint test ## Run all checks

clean: ## Remove Xcode build products
	$(XCODEBUILD) clean
