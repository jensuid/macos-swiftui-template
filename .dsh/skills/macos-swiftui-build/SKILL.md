---
name: macos-swiftui-build
description: Build, test, package, and review this macOS 13+ SwiftUI app from a Linux coding host using GitHub-hosted macOS CI. Use for code changes, CI failures, universal ad-hoc artifacts, and Ventura 13 acceptance checks.
whenToUse: Use when implementing or verifying changes, diagnosing CI failures, producing an app artifact, or preparing a release in this repository.
---

# macOS SwiftUI build workflow

This repository is developed from a Linux coding host. Builds, tests, and packaging run only in GitHub Actions on hosted macOS runners. The 2012 MacBook runs downloaded artifacts; it is never the build machine.

## Source of truth

Read and follow these files first:

- `scripts/verify.sh` — generates the Xcode project, runs the `AppCore` tests, builds the app.
- `scripts/package.sh` — archives a universal app, ad-hoc signs it, checks min OS/architectures/signature, zips it.
- `scripts/ci-macos.sh` — agent-facing status/wait/logs/artifact helper around GitHub Actions (requires authenticated `gh`).
- `.github/workflows/ci.yml` — the scheduled execution of both scripts.
- `docs/ci.md` — CI, artifacts, Gatekeeper, and private-repo cost notes.
- `docs/architecture.md` — decisions and project layout.
- `docs/agent-guide.md` — one-page guide to this skill and `scripts/ci-macos.sh`.

If this skill conflicts with those files, the scripts, workflow, and docs win; update this skill after fixing them.

## Hard rules

- Do not attempt macOS builds or packaging on Linux or on the MacBook. Push and let CI run `scripts/verify.sh` / `scripts/package.sh`.
- Keep the deployment target at macOS 13.0 (`MACOSX_DEPLOYMENT_TARGET`, `LSMinimumSystemVersion`, and the Mach-O `minos`) unless the owner explicitly changes it.
- Every artifact must be universal (`arm64` + `x86_64`), ad-hoc signed, and not notarized. There is no Developer ID, App Store, or paid Apple entitlement.
- Never attach a self-hosted runner to a public repository.
- Never write tokens or credentials into the repo, logs, commit messages, or this skill.
- Do not change the workflow, signing, runner images, XcodeGen pin, bundle identifier, or deployment target without owner approval.
- Keep `AppCore` free of SwiftUI/AppKit so logic stays testable and portable; put UI in `App/Sources`.

## Current pipeline

- `verify (arm64)` on `macos-26` and `verify (x86_64)` on `macos-26-intel`: XcodeGen generate, `swift test` for `AppCore`, `xcodebuild build` for the app.
- `package` on `macos-26`, after both verify jobs pass: universal archive, ad-hoc sign, verify, zip, upload artifact `MacSwiftUITemplate-universal-<sha>.zip`.
- `scripts/ci-macos.sh` wraps status, wait (with timeout), failed-log summary, and artifact download. It never builds locally.
- Standard hosted runners are free for public repositories. Private repositories consume the account's included compute credit.
- The runner's default toolchain is Xcode 26.6; XcodeGen is pinned to 2.49.1 with a SHA-256 check. Do not change these casually.
- There are no app test targets or UI tests yet. Do not claim they ran.

## Loop

1. Read `docs/architecture.md` and the relevant source before editing.
2. Make the change. Put new logic in `AppCore` with tests under `Core/Tests/AppCoreTests` when possible.
3. Commit and push a branch, open a pull request, or run the workflow manually (`workflow_dispatch`).
4. Monitor CI with `scripts/ci-macos.sh` (requires an authenticated `gh`):
   - `scripts/ci-macos.sh status`
   - `scripts/ci-macos.sh wait --timeout 900` (exit 0 = success, 1 = failure, 2 = timeout/error)
   - `scripts/ci-macos.sh logs` after a failure
   - If `gh`/a token is unavailable, use the GitHub API or ask the owner for the run URL; do not invent results.
5. On failure, identify the first real error, fix it, push again, and report the run URL.
6. On success, download the artifact when authorized:
   `scripts/ci-macos.sh artifact`
   (fallback: `gh run download <run-id> -n "MacSwiftUITemplate-universal-<sha>"`)
   If you cannot download it, report that the artifact is unverified.

## Artifact acceptance

`scripts/package.sh` must report all of the following before an artifact is releasable:

- `lipo -archs` contains both `arm64` and `x86_64`;
- `LSMinimumSystemVersion` and the Mach-O `minos` are both `13.0`;
- `codesign --verify --deep --strict` passes for the ad-hoc signature;
- the `.app` launches on macOS 13 (manual Ventura check below).

## Ventura 13 acceptance (manual, owner)

CI runs on macOS 26. Before a release, download the artifact, unzip it, and on the MacBook running Ventura 13.7.8:

1. Move the app to `/Applications`.
2. First launch: right-click → **Open** (macOS 13/14), or System Settings → Privacy & Security → **Open Anyway** (macOS 15+), or run `xattr -dr com.apple.quarantine "/Applications/MacSwiftUITemplate.app"`.
   Once Finder has opened it once, launch it from Terminal with `open -a "/Applications/MacSwiftUITemplate.app"`. `xattr` is optional and only works against the real app path.
3. Check that the window opens, the main flow works, and the UI is responsive on the Intel HD 4000 / OCLP setup.
4. Record the result and any performance or rendering issue.

An app that only passes CI on macOS 26 is not release-verified for the macOS 13 minimum.

## Common failures

- **“only available in macOS 14.0 or newer”** — the code used a newer API. Remove it or guard it with `if #available(macOS 14, *)`; never raise the target without approval.
- **XcodeGen version or missing `xcodegen`** — CI must use the pinned version/checksum. Fix the workflow, not the local machine.
- **Signing failure** — builds are intentionally `CODE_SIGNING_ALLOWED=NO` and signed ad-hoc afterwards. Do not introduce a team, provisioning profile, or Developer ID.
- **Tests pass locally but not in CI** — CI is authoritative. There is no local macOS build here; report what you actually observed.
- **`gh` missing or cache permission denied** — the helper needs an authenticated `gh` CLI. In a sandbox that cannot create `~/.cache/gh`, set `XDG_CACHE_HOME` to a writable directory (for example `.artifacts/gh-cache`). Never commit tokens.

## Cross-agent use

Non-DSH agents should read `AGENTS.md`, `docs/ci.md`, and `docs/architecture.md`. DSH discovers this skill automatically from `.dsh/skills` when the session starts at the repository root. Do not create competing copies of the SOP; adapters must point at the same scripts and docs.

## Reporting

When done, report: run URL, job results (arm64, x86_64, package), which artifact was produced, tests that actually ran, and any manual step left unverified (especially the Ventura 13 check).
