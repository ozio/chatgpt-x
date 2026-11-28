# ChatGPT X: Theos builds, direct USB installs and device checks (see docs/development.md).
PYTHON ?= python3
PHONE_ARGS ?=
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
.PHONY: toolchain toolchain-doctor
toolchain:
	$(PYTHON) tools/theos/bootstrap.py
toolchain-doctor:
	$(PYTHON) tools/theos/doctor.py
# Third-party build inputs, fetched and built into .artifacts/deps/ (see docs/building.md).
.PHONY: deps deps-check roots
deps:
	$(PYTHON) scripts/deps.py
deps-check:
	$(PYTHON) scripts/deps.py --check
# Refresh the bundled TLS trust store from this Mac's public system roots.
roots:
	security find-certificate -a -p /System/Library/Keychains/SystemRootCertificates.keychain > support/native-api/transport/system-public-roots.pem
