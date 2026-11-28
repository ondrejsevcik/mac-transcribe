PREFIX ?= $(HOME)/.local

build:
	swift build -c release

# The plugin path is passed explicitly because SwiftPM does not always find the Swift Testing
# macro plugin when only the Command Line Tools are installed.
test:
	swift test -Xswiftc -plugin-path -Xswiftc "$$(dirname "$$(xcrun --find swiftc)")/../lib/swift/host/plugins/testing"

# End-to-end checks with real audio; needs ffmpeg and the models.
smoke: build
	Tests/smoke.sh

install: build
	install -d $(PREFIX)/bin
	install .build/release/transcribe $(PREFIX)/bin/transcribe

uninstall:
	rm -f $(PREFIX)/bin/transcribe

.PHONY: build test smoke install uninstall
