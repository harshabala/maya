# Runbook: macOS standalone app build, codesigning, and release

This runbook covers compiling, packaging, locally testing, and officially signing/notarizing the standalone `Maya.app` macOS bundle.

## 1. Prerequisites

- **macOS**: 14.0 (Sonoma) or newer on Apple Silicon or Intel Mac.
- **Rust Toolchain**: `cargo` and `rustc` (1.90+ recommended).
- **Swift / Xcode**: Swift 5.10+ (Command Line Tools or Xcode 15+).
- **Signing Tools**: Built-in macOS `codesign` and `spctl`.
- **For Official Release**: An active Apple Developer Program membership with a `Developer ID Application` certificate installed in macOS Keychain.

## 2. Automated Packaging Script

Maya provides a single automated script that compiles release binaries and structures the `.app` bundle:

```bash
./scripts/package_macos.sh
```

The script performs the following four stages:
1. Compiles `maya-daemon` in release mode via `cargo build --release -p maya-daemon`.
2. Compiles `Maya` in release mode via `swift build -c release` in `apps/macos/`.
3. Creates the standard macOS bundle structure under `dist/Maya.app/` with `Info.plist` and places `maya-daemon` inside `dist/Maya.app/Contents/MacOS/`.
4. Codesigns the nested daemon, frontend executable, and bundle (using Developer ID if specified, or ad-hoc signature for local execution).

## 3. Bundle Structure & Daemon Discovery

The resulting bundle layout is self-contained:

```text
dist/Maya.app/
└── Contents/
    ├── Info.plist
    ├── MacOS/
    │   ├── Maya           # SwiftUI frontend executable
    │   └── maya-daemon    # Rust vehicle core daemon binary
    └── Resources/
```

### Automatic Daemon Discovery
When launched, `MayaKit.CoreLocator` inspects `Bundle.main.executableURL` and checks for `maya-daemon` in the adjacent `Contents/MacOS/` folder. This ensures the app operates fully self-contained without requiring external terminal commands or hardcoded repo paths.

## 4. Local Testing (Ad-Hoc Signing)

When building for local testing without an Apple Developer certificate, run:

```bash
./scripts/package_macos.sh
```

Because `DEVELOPER_ID_APPLICATION` is unset, the script automatically applies an ad-hoc signature (`codesign -s -`). This satisfies macOS ARM64 code execution requirements.

### Launching locally
```bash
# Launch directly from Finder or terminal:
open dist/Maya.app

# Or launch the binary directly to inspect standard output/error:
./dist/Maya.app/Contents/MacOS/Maya
```

## 5. Official Distribution: Developer ID Signing

To sign for external distribution on macOS systems with Gatekeeper enabled:

1. Identify your installed signing identity:
   ```bash
   security find-identity -v -p codesigning
   # Look for: "Developer ID Application: Your Name (TEAM_ID)"
   ```

2. Export the identity name:
   ```bash
   export DEVELOPER_ID_APPLICATION="Developer ID Application: Your Name (TEAM_ID)"
   ```

3. Run the packaging script:
   ```bash
   ./scripts/package_macos.sh
   ```

The script signs the binary components with Hardened Runtime (`--options runtime`) and secure timestamps (`--timestamp`), required by Apple Gatekeeper:
- `codesign --sign "$DEVELOPER_ID_APPLICATION" --options runtime --timestamp dist/Maya.app/Contents/MacOS/maya-daemon`
- `codesign --sign "$DEVELOPER_ID_APPLICATION" --options runtime --timestamp dist/Maya.app/Contents/MacOS/Maya`
- `codesign --sign "$DEVELOPER_ID_APPLICATION" --options runtime --timestamp dist/Maya.app`

4. Verify signature validity:
   ```bash
   codesign --verify --deep --strict --verbose=2 dist/Maya.app
   spctl --assess --type execute --verbose dist/Maya.app
   ```

## 6. Apple Notarization & Stapling

Before distributing `Maya.app` outside the Mac App Store, notarize the application bundle with Apple's notary service.

1. Create a zip archive preserving file permissions:
   ```bash
   ditto -c -k --keepParent dist/Maya.app dist/Maya.zip
   ```

2. Submit for notarization using `notarytool`:
   ```bash
   # Using keychain credentials stored via `xcrun notarytool store-credentials`:
   xcrun notarytool submit dist/Maya.zip --keychain-profile "AC_PASSWORD" --wait
   ```

3. Once notarization succeeds, staple the ticket to the bundle:
   ```bash
   xcrun stapler staple dist/Maya.app
   ```

4. Confirm Gatekeeper acceptance:
   ```bash
   spctl --assess --type execute --verbose dist/Maya.app
   # Output should indicate: accepted, source=Notarized Developer ID
   ```

## 7. Troubleshooting

- **`maya-daemon not found` on launch**: Verify that `maya-daemon` exists and is executable in `dist/Maya.app/Contents/MacOS/maya-daemon`.
- **Command Line Tools SDK Warning**: If building with CLT on newer macOS releases, ensure `verify.sh` or `package_macos.sh` sets `SDKROOT` to `MacOSX26.sdk` if default CLT headers lack the SwiftUI macro plugin.
- **Gatekeeper Blocked**: If testing a non-notarized build copied from another machine, clear the quarantine attribute: `xattr -d com.apple.quarantine dist/Maya.app`.
