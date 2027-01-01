# CI and artifacts

The workflow lives in `.github/workflows/ci.yml`. It runs on push, pull request, and manual dispatch.

| Job | Runner | What it proves |
|---|---|---|
| `verify (arm64)` | `macos-26` (Apple Silicon) | XcodeGen generation, `AppCore` tests, and app build on arm64 |
| `verify (x86_64)` | `macos-26-intel` | the same verification on Intel |
| `package` | `macos-26` | universal (arm64 + x86_64) `.app`, ad-hoc signed, verified, zipped |

The `package` job depends on both `verify` jobs. It uploads the artifact
`MacSwiftUITemplate-universal-<sha>.zip` and keeps it for 14 days.

Standard GitHub-hosted runners are free for public repositories. Private
repositories consume the account's included compute credit (about 193 macOS
minutes per month on GitHub Free at the current macOS rate); keep private-repo
runs focused on branches, pull requests, or releases. Do not attach a
self-hosted runner to a public repository.

## Toolchain

- Runner images are pinned to `macos-26` and `macos-26-intel`.
- The runner's default Xcode is 26.6.
- XcodeGen is pinned in the workflow to 2.49.1 and checked against its SHA-256.
- The app target uses Swift 6 language mode and a macOS 13.0 deployment target.
- No secrets, Apple Developer account, or notarization are used.

## Local builds are not the workflow

The coding agent runs on Linux. The 2012 MacBook is a runtime target, not a
builder. Do not run `scripts/verify.sh` or `scripts/package.sh` on either one;
push and let CI run them. The scripts require macOS, Xcode, and XcodeGen.

For reference, the CI commands are:

```bash
xcodegen generate
(cd Core && swift test)
xcodebuild build -project MacSwiftUITemplate.xcodeproj -scheme MacSwiftUITemplate \
  -configuration Debug -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO

xcodebuild archive -project MacSwiftUITemplate.xcodeproj -scheme MacSwiftUITemplate \
  -configuration Release -destination 'generic/platform=macOS' \
  -archivePath build/MacSwiftUITemplate.xcarchive \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO
codesign --force --sign - --timestamp=none build/MacSwiftUITemplate.xcarchive/Products/Applications/MacSwiftUITemplate.app
```

## Agent CI helper

`scripts/ci-macos.sh` wraps read-only GitHub Actions operations for coding agents. It requires an authenticated `gh` CLI and never runs a local build:

| Command | Effect |
|---|---|
| `status` | Show the latest run of `ci.yml` |
| `wait --timeout 900` | Poll until the run finishes; exit 0 = success, 1 = failure, 2 = timeout/error |
| `logs` | Save failed-step logs under `.artifacts/ci/` and print a bounded summary |
| `artifact` | Download the universal zip under `.artifacts/download/<run>/` and print its path |

Options: `--repo OWNER/NAME`, `--run ID`, `--timeout`, `--interval`, `--dest`; run with `--help` for the full list. Logs and artifacts are ignored by Git.

Requirements and notes:

- Run `gh auth login` on the machine doing the monitoring. Keep the token in the gh configuration or environment; never in this repository. Pushing changes to workflow files requires the `workflow` scope.
- In a sandbox where `gh` cannot create `~/.cache/gh`, set `XDG_CACHE_HOME` to a writable directory (for example `.artifacts/gh-cache`).
- Set `GH_BIN` to use a gh executable outside `PATH`.
- The helper does not replace the CI lifecycle: it only reads run status, logs, and artifacts.

## Verifying an artifact

The packaging script checks all of these before upload:

- `lipo -archs` reports both `arm64` and `x86_64`;
- `LSMinimumSystemVersion` and the Mach-O `minos` are `13.0`;
- `codesign --verify --deep --strict` passes for the ad-hoc signature.

### Install on the MacBook (Ventura 13.7.8)

1. Download the artifact from the workflow run and unzip it.
2. Move `MacSwiftUITemplate.app` to `/Applications`.
3. On first launch, ad-hoc signing is blocked by Gatekeeper. Use one of:
   - macOS 13/14: right-click the app → **Open** → confirm;
   - macOS 15+: **System Settings → Privacy & Security → Open Anyway**;
   - Terminal: `xattr -dr com.apple.quarantine "/Applications/MacSwiftUITemplate.app"`.
4. The app must launch and its main flow must work on Ventura 13.7.8 before a release is called verified.

The app is intentionally not notarized. A "damaged" message normally means the signature is invalid, not that the app is missing a developer account; the package checks above must pass.

After Finder has opened the app once, launch it from Terminal with
`open -a "/Applications/MacSwiftUITemplate.app"`. The `xattr` command is
optional and only applies to the actual app path; it is not required after a
successful Finder **Open**.

## Private repositories

If the repository is private, the same workflow still works, but hosted macOS minutes count against the account's included compute credit. Before adding more jobs:

- move pure logic tests to a Linux job when `AppCore` stays Foundation-only;
- run the full macOS matrix on main/tags and keep pull-request runs minimal;
- reuse caches for SwiftPM only when there are dependencies.

There is no Developer ID, notarization, App Store, or paid entitlement support in this template. Features such as iCloud, Push, App Groups, or Sign in with Apple would require a paid Apple Developer account and a new signing decision by the owner.
