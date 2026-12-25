<div align="center">
  <img src="assets/keyboard-preview.svg" alt="iOS AI Keyboard. Original crimson interface illustration showing writing modes, a proposal preview and native keyboard keys; not an actual screenshot." width="100%">

  <h3>Make the words yours.</h3>
  <p>A native iOS keyboard for everyday typing, with an optional AI writing assistant that stays under your control.</p>
  <p><a href="https://github.com/Rivalic/ios-ai-keyboard/releases"><strong>Download beta</strong></a> &nbsp;?&nbsp; <a href="BUILD_AND_TEST.md">Build &amp; test</a> &nbsp;?&nbsp; <a href="docs/WRITING_ENDPOINT.md">Writing API</a> &nbsp;?&nbsp; <a href="PRIVACY.md">Privacy</a></p>
  <code>Swift</code> &nbsp; <code>SwiftUI</code> &nbsp; <code>UIKit</code> &nbsp; <code>iOS 15+</code> &nbsp; <code>MIT</code>
</div>

---

## Overview

**iOS AI Keyboard** combines a SwiftUI companion app and a native UIKit keyboard extension. Type normally with local suggestions, or explicitly connect your own compatible HTTPS writing service to review and apply AI-generated alternatives. The dark Crimson interface uses readable controls and opaque key labels, with an adaptive light appearance.

This is an open-source development beta, not an App Store release or a managed AI service.

## What it does

<table>
<tr>
<td width="50%"><h3>01 ? Native typing</h3>Letters, numbers, symbols, shift, return, deletion, space, globe switching and lightweight local suggestions. No model or network is required for normal typing.</td>
<td width="50%"><h3>02 ? Rewrite options</h3>Request up to ten distinct alternatives for the selected writing mode through your own compatible service. One confirmed action makes one request; no fake padding or automatic retry.</td>
</tr>
<tr>
<td><h3>03 ? Review before editing</h3>Inspect proposal text before Apply or Append. Context-checked editing and Undo guard against changes landing in the wrong document.</td>
<td><h3>04 ? Optional AI, by design</h3>Full Access, an explicitly configured HTTPS bridge and per-excerpt consent are required. Device-only storage holds the pairing; the provider key stays on your server.</td>
</tr>
</table>

### Six writing modes

| Mode | Purpose |
| :--- | :--- |
| **General** | Refine a draft while preserving its intended meaning. |
| **Casual** | Suggest a more natural, conversational alternative. |
| **Formal** | Suggest a more professional alternative. |
| **Shorten** | Produce more concise phrasing. |
| **Expand** | Develop the existing draft without inventing facts. |
| **Continue Writing** | Propose an append-only continuation of the draft. |

The actual number and quality of alternatives depend on the compatible service. Offline suggestions are deterministic English assistance, **not** a full grammar checker or an on-device language model.

## Architecture

```text
SwiftUI companion app                  UIKit keyboard extension
  Setup / practice / settings            Native keys / local suggestions
  Device-only Keychain                   Proposal preview / guarded editing
              |                               |
              +------ explicit pairing ------+
                                              |
                                      Confirm selected excerpt
                                              |
                                      Your HTTPS writing bridge
                                              |
                                      Your configured model provider
```

| Layer | Implementation |
| :--- | :--- |
| Companion UI | SwiftUI |
| Keyboard extension | UIKit, UITextDocumentProxy |
| Local writing | Deterministic Swift writing and suggestion logic |
| Optional networking | Foundation URLSession, HTTPS JSON API |
| Pairing | Device-only Keychain, explicit short-lived local clipboard transfer |
| Testing | Portable Swift tests, Python structural/source tests, GitHub Actions Xcode workflow |

## Install the development beta

1. Visit [Releases](https://github.com/Rivalic/ios-ai-keyboard/releases) and download the IPA once an audited release is available. Compare the SHA-256 against the release manifest.
2. Re-sign the IPA for your device using your own supported Apple development/personal account and a compatible signing tool. The exported beta is **ad-hoc, not provisioned for installation**; it contains both the arm64 app and its embedded keyboard extension.
3. Enable Developer Mode when required. Open **Settings ? General ? Keyboard ? Keyboards ? Add New Keyboard**, select the new keyboard, then test it in an ordinary non-secure text field.
4. Try local typing with Full Access off. Set up optional AI separately only if you operate a compatible writing service.

The beta is not guaranteed to install on every device or signing account. Free personal provisioning has Apple limits and may require periodic re-signing. No signing identity, provisioning profile or developer credentials are included. See [the build and test guide](BUILD_AND_TEST.md) for supported routes.

## Build from source

The shared Xcode project scheme is `AIKeyboard`. Open `AIKeyboard.xcodeproj` on macOS, use identifiers/team you own, and build both app and keyboard extension. App Groups are optional and disabled by default.

On Linux or Windows/WSL, a compatible official [xtool](https://github.com/xtool-org/xtool) release supports a development build with a legitimately acquired Apple SDK:

```sh
xtool dev build --scheme AIKeyboard --configuration debug --ipa
```

Read [official xtool Linux setup](https://xtool.sh/documentation/xtool/installation-linux/) and [project build notes](BUILD_AND_TEST.md) before setup. The GitHub Actions workflow runs native simulator build checks and can produce an optional device artifact. Simulator output is not an iPhone IPA.

### Developer checks

```sh
python3 scripts/test_project_structure.py
python3 scripts/test_verify_bundle.py
python3 scripts/test_gemini_client_boundaries.py
bash scripts/test_portable.sh
```

Regenerate the Xcode project deterministically with `python3 scripts/generate_xcode_project.py`.

## Connect your own AI service

Read the [compatible writing API contract](docs/WRITING_ENDPOINT.md). You need a compatible HTTPS bridge and a separate per-install bearer token. Pair the host and keyboard using the app's explicit setup controls. **Never put your model API key into the keyboard.** The model provider's key belongs on your own server.

The repository contains the native client only: no hosted backend, default AI endpoint, API key, device token, analytics SDK or remote account system. Model quotas, pricing, safety behavior and applicable terms depend on the service you operate. Use only fictional, non-sensitive text with unpaid/demo model services.

## FAQ

**Does typing require internet or Full Access?** No. Ordinary typing and basic offline suggestions work without either. Optional cloud writing does require Full Access and an explicitly confirmed request.

**Are ten AI alternatives guaranteed?** No. The client displays up to ten distinct valid returned alternatives. A service may return fewer or fail; the client does not invent missing results.

**Is text automatically uploaded?** No. The keyboard requests optional AI only after a user confirms the selected bounded excerpt and configured destination. For details, read the [privacy notes](PRIVACY.md).

**Is the IPA signed for direct installation?** No. Re-signing with your own compatible developer identity and embedded extension provisioning is required. Compilation and structure checks do not guarantee installation on every device.

## Project status

Native development beta. This repository includes the Swift app and keyboard extension, API contract and source tests. The release notes record the exact exported build, integrity hash and validation scope. The interface graphic above is an original design illustration, not a device screenshot.

## License

[MIT](LICENSE). All use and distribution remain subject to applicable Apple and model-provider terms.

<div align="center"><sub>BUILT FOR INTENTIONAL WRITING ? NATIVE ? LOCAL-FIRST TYPING</sub></div>
