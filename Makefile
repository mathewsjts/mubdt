APP := build/MUBDT.app
BUNDLE_ID := com.mathewsjts.mubdt

.PHONY: build open refresh quit

build:
	./scripts/build-app.sh

open:
	open $(APP)

# Quits the running app before rebuilding it, so the new build is the one that opens.
refresh: quit build open

# Asks the app to quit and waits up to 5s for it to exit, then kills it.
quit:
	@if pgrep -xq MUBDT; then \
		osascript -e 'tell application id "$(BUNDLE_ID)" to quit' >/dev/null 2>&1 || true; \
		for _ in $$(seq 25); do pgrep -xq MUBDT || exit 0; sleep 0.2; done; \
		pkill -x MUBDT || true; \
	fi
