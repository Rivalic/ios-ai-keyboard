# Crimson Keyboard for iOS

A native SwiftUI companion app and UIKit keyboard extension with a dark crimson-glass interface. This independently packaged, sanitized development beta is not an App Store release or an install-ready signed IPA.

## Features

- Everyday typing with letters, symbols, shift, space, delete, return and the globe keyboard switcher.
- Lightweight, deterministic offline English suggestions and basic improvement/spacing assistance. The keyboard works with Full Access disabled; offline mode is not a full grammar checker or an on-device language model.
- Optional **General, Casual, Formal, Shorten, Expand and Continue Writing** actions through your own compatible HTTPS writing bridge. Each selected action makes one explicitly confirmed request and can show up to ten distinct alternatives actually returned by the service. No artificial padding or automatic provider retry. Continue Writing proposes an append-only suffix.
- Proposal preview, guarded Apply/Append and Undo, with document/context checks before editing.
- Companion configuration, a keyboard practice area and separate device-only storage for optional bridge pairing.

The app contains **no default AI endpoint, provider API key, device token, Apple signing identity, provisioning profile, analytics SDK or remote account**. An optional AI feature must be configured by the device owner. The client does not include or deploy a server. Model quotas, pricing, safety behavior and terms depend on the service you operate.

## Download the beta IPA

When a verified beta IPA is published, use the repository's Releases page and compare its SHA-256. The source may be available before the release artifact. The device IPA includes a genuine arm64 host app and embedded keyboard extension, packaged as an **ad-hoc development build requiring re-signing**. Do not install it directly or assume it is compatible with every iOS/device/signing account. No certificate or Apple developer credentials are included. Version: 1.1.0, build 2 (sanitized beta).

## Build and sign

The shared Xcode scheme is `AIKeyboard`, targeting iOS 15+. On macOS, open `AIKeyboard.xcodeproj`, select identifiers/team you own, and build both app and embedded extension. The optional App Group configuration is not enabled by default. Do not reuse someone else's team, provisioning profile or registered App IDs.

The GitHub Actions workflow can build and smoke-launch the unsigned Simulator app. Manually dispatch the optional device-artifact job when needed; Simulator output is not an iPhone IPA. See [build and test notes](BUILD_AND_TEST.md).

### Optional Linux / Windows-WSL route

- Follow the [official xtool installation documentation](https://xtool.sh/documentation/xtool/installation-linux/) and use the authentic Apple SDK/Xcode archive with appropriate access. Native Xcode-project build support requires a compatible xtool release; check the official docs and release notes.
- Build with the shared scheme (for compatible xtool v2 builds):

```sh
xtool dev build --scheme AIKeyboard --configuration debug --ipa
```

- Sign/install a compatible device IPA using your own supported Apple developer/personal account and signing tool. One possible personal-development path is the official [xtool project](https://github.com/xtool-org/xtool), using its documented authentication, device pairing and install commands on your trusted machine. Never share Apple credentials or signing material. Free personal provisioning has Apple limits and periodic re-signing requirements; a compatible development profile and embedded extension signature are still required.
- Enable Developer Mode when required, then Settings > General > Keyboard > Keyboards > Add New Keyboard. Test ordinary typing with Full Access off first. A beta artifact will be published only after structural and privacy checks; do not interpret compilation as verification of installation on your device.

## Optional AI setup

Read [the writing API contract](docs/WRITING_ENDPOINT.md) and [privacy notes](PRIVACY.md). Supply your own compatible HTTPS bridge and separate device bearer token. Never paste a provider API key into the app. Cloud writing is disabled by default, requires Full Access and explicit per-excerpt confirmation. For unpaid/demo provider services use only fictional, non-sensitive text.

## Dev checks

```sh
python3 scripts/test_project_structure.py
python3 scripts/test_verify_bundle.py
python3 scripts/test_gemini_client_boundaries.py
bash scripts/test_portable.sh
```

The Xcode project is generated deterministically by `python3 scripts/generate_xcode_project.py`.

MIT license. All use and distribution remain subject to applicable Apple and model-provider terms.
