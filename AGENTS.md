# Agent instructions

This is a macOS 13+ SwiftUI template built from a Linux coding host. Builds, tests, and packaging happen only in GitHub Actions on hosted macOS runners. The 2012 MacBook only runs artifacts.

## Read first

- `docs/architecture.md` — decisions and layout
- `docs/ci.md` — workflow, artifacts, Gatekeeper, runner/cost notes
- `scripts/verify.sh`, `scripts/package.sh`, `.github/workflows/ci.yml` — the executable source of truth

For DSH, the project skill is `.dsh/skills/macos-swiftui-build/SKILL.md` and loads automatically when the session starts at the repository root.

## Hard rules

- Never run macOS builds or packaging on Linux or on the MacBook.
- Minimum macOS stays `13.0` unless the owner explicitly changes it.
- Artifacts stay universal (`arm64` + `x86_64`), ad-hoc signed, and not notarized.
- No Apple Developer account, Developer ID, App Store, or paid entitlements in this workflow.
- Never attach a self-hosted runner to a public repository.
- No secrets or tokens in the repo, logs, or commits.
- Do not change the workflow, signing, runner images, XcodeGen pin, bundle ID, or deployment target without owner approval.
- Keep `AppCore` free of SwiftUI/AppKit; UI belongs in `App/Sources`.

## Loop

1. Read the architecture doc and the relevant source.
2. Edit. Add logic tests in `Core/Tests/AppCoreTests` when the change is testable.
3. Commit, push a branch/PR, or run the workflow manually.
4. Watch CI with a bounded wait:
   - `gh run list --workflow ci.yml --limit 5`
   - `gh run view <run-id> --log-failed`
   - Fall back to the GitHub UI/API if `gh` is unavailable.
5. Fix the first real failure and rerun. Do not claim success without a run URL.
6. Download the artifact when authorized:
   `gh run download <run-id> -n "MacSwiftUITemplate-universal-<sha>"`

## CI map

- `verify (arm64)` — `macos-26`
- `verify (x86_64)` — `macos-26-intel`
- `package` — `macos-26`, after both verify jobs pass; uploads `MacSwiftUITemplate-universal-<sha>.zip`

Standard hosted runners are free for public repositories; private repositories consume included compute credit. XcodeGen is pinned to 2.49.1 with a SHA-256 check; the runner uses Xcode 26.6 by default.

## Acceptance

- `scripts/package.sh` passes its `lipo`, `minos`/`LSMinimumSystemVersion` (13.0), and `codesign --verify --deep --strict` checks.
- Before release, the owner runs the artifact on the MacBook (Ventura 13.7.8): right-click → Open, or `xattr -dr com.apple.quarantine`; then checks launch, main flow, and responsiveness.
- CI only runs on macOS 26; the Ventura 13 check is mandatory before calling a release verified.

When reporting, include the run URL, job results, artifact name, tests that actually ran, and any manual step still unverified.
