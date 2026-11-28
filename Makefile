PREFIX ?= $(HOME)/.local

build:
	swift build -c release

test:
	swift test

install: build
	install -d $(PREFIX)/bin
	install .build/release/transcribe $(PREFIX)/bin/transcribe

uninstall:
	rm -f $(PREFIX)/bin/transcribe

.PHONY: build test install uninstall
