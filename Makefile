# ChatGPT X: Theos builds, direct USB installs and device checks (see docs/development.md).
PYTHON ?= python3
PHONE_ARGS ?=
# DEVICE=name picks a profile from make phone-setup when several devices are set up.
ifdef DEVICE
PHONE_ARGS += --device $(DEVICE)
endif
.PHONY: phone phone-build phone-install phone-check phone-doctor phone-screen
phone: deps
	$(PYTHON) scripts/phone.py deploy $(PHONE_ARGS)
phone-build: deps
	$(PYTHON) scripts/phone.py build $(PHONE_ARGS)
phone-install:
	$(PYTHON) scripts/phone.py install $(PHONE_ARGS)
phone-check:
	$(PYTHON) scripts/phone.py check $(PHONE_ARGS)
phone-doctor:
	$(PYTHON) scripts/phone.py doctor $(PHONE_ARGS)
phone-screen:
	$(PYTHON) scripts/phone.py screen $(PHONE_ARGS)
.PHONY: phone-restart
phone-restart:
	$(PYTHON) scripts/phone.py restart $(PHONE_ARGS)
# One-time device setup: profile, SSH key, USB tunnel (NAME=ipad to choose the profile name).
.PHONY: phone-setup phone-touch-install phone-touch-uninstall phone-touch-ping
phone-setup:
	$(PYTHON) scripts/phone_setup.py $(if $(NAME),--name $(NAME))
# Touch input for tap/swipe/longpress; installing or removing it restarts the device's UI.
phone-touch-install:
	$(PYTHON) scripts/phone.py touch-install $(PHONE_ARGS)
phone-touch-uninstall:
	$(PYTHON) scripts/phone.py touch-uninstall $(PHONE_ARGS)
phone-touch-ping:
	$(PYTHON) scripts/phone.py touch-ping $(PHONE_ARGS)
.PHONY: toolchain toolchain-doctor
toolchain:
	$(PYTHON) tools/theos/bootstrap.py
toolchain-doctor:
	$(PYTHON) tools/theos/doctor.py
# Offline checks: fixtures against the app sources on the Mac (see docs/testing.md).
.PHONY: test
test: deps
	$(PYTHON) scripts/test.py $(if $(ONLY),--only $(ONLY))
# End-to-end on the device: acceptance build with offline fixtures, then the ordinary build again (see docs/e2e.md).
.PHONY: e2e
e2e: deps
	$(PYTHON) scripts/e2e.py $(PHONE_ARGS) $(foreach s,$(ONLY),--only $(s))
# Kit gallery (ChatGPTXKit): build the IPA; install it and open a page on the device.
.PHONY: gallery gallery-install gallery-open gallery-sweep
gallery:
	$(PYTHON) scripts/build-gallery.py
gallery-install:
	$(PYTHON) scripts/phone.py gallery-install $(PHONE_ARGS)
gallery-open:
	$(PYTHON) scripts/phone.py open --url 'chatgptxkit://page/$(PAGE)$(if $(QUERY),?$(QUERY))' $(PHONE_ARGS)
gallery-sweep:
	$(PYTHON) scripts/gallery_sweep.py $(PHONE_ARGS) $(PAGES)
# Third-party build inputs, fetched and built into .artifacts/deps/ (see docs/building.md).
.PHONY: deps deps-check roots
deps:
	$(PYTHON) scripts/deps.py
deps-check:
	$(PYTHON) scripts/deps.py --check
# Refresh the bundled TLS trust store from this Mac's public system roots.
roots:
	security find-certificate -a -p /System/Library/Keychains/SystemRootCertificates.keychain > third-party/mbedtls/system-public-roots.pem

# Public release. Only publish writes to GitHub, and only from the tip of main.
.PHONY: bump release publish
bump:
	$(PYTHON) scripts/release.py bump $(if $(VERSION),--version $(VERSION))
release: deps
	$(PYTHON) scripts/release.py build
publish: test release
	$(PYTHON) scripts/release.py publish
