# Build and test

Use an Apple SDK accessible through official tooling. macOS/Xcode is the primary build toolchain. The shared scheme is AIKeyboard; the host embeds KeyboardExtension.appex. The checked-in workflow runs tests and a Simulator smoke build on a standard GitHub macOS runner. If deliberately dispatched with the unsigned-device option, it packages a device-target build that must be re-signed before installation.

The optional documented xtool v2 Linux/WSL route can compile the Xcode project with a compatible SDK. Check official versions and install instructions; if an extension/build step fails, do not present a partial artifact as an IPA. Build the project using the shared AIKeyboard scheme. For physical-device installation use your own Apple account, registered IDs and permitted development provisioning. Free personal-team limitations apply. Because the exact sanitized beta has not been device-tested, no on-device success is claimed.

The source checks are in scripts/. Portable Swift tests use a supported Swift compiler; native XCTest/Simulator validation requires the corresponding Apple SDK. The bundle verifier checks architecture, identity relationships, versions and embedded keyboard metadata. A build artifact is not a valid installation signature.
