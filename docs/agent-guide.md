# Agent guide — DSH skill and CI helper

Practical guide for coding agents working on a project created from this template.
Builds and packaging run only on GitHub-hosted macOS runners; the agent's Linux
host and the 2012 MacBook never build.

## At a glance

| Need | Use |
|---|---|
| DSH skill | `.dsh/skills/macos-swiftui-build/SKILL.md` — loaded automatically when the session starts at the repository root |
| Other coding agents | `AGENTS.md`, then `docs/ci.md` and `docs/architecture.md` |
| CI status, logs, artifacts | `scripts/ci-macos.sh` (requires an authenticated `gh` CLI) |
| Build/test/package definitions | `scripts/verify.sh`, `scripts/package.sh`, `.github/workflows/ci.yml` |
| Artifact to run on macOS 13 | Download with `scripts/ci-macos.sh artifact`; test on the target Mac |

The skill and helper are thin layers over the same scripts and workflow. If they
disagree with the repository, the scripts/workflow win — fix the docs.

Versi Bahasa Indonesia, fokus dari spec sampai aplikasi berjalan:
[panduan-implementasi.id.md](panduan-implementasi.id.md).

## 1. One-time setup

### DSH

1. Start the DSH session at the **repository root**.
2. The project skill `macos-swiftui-build` is discovered from
   `.dsh/skills/macos-swiftui-build/SKILL.md`; no installation or restart is
   needed. Its name and description appear in the session skill catalog.
3. Load it with the `skill` tool when the task is about building, verifying,
   packaging, or reviewing this app. The skill points to the same scripts and
   docs listed here.

If the skill does not appear: confirm the session was started at the repository
root (the nearest directory with `.git`), check the `name`/`description`
frontmatter in `SKILL.md`, then start a new session.

### GitHub CLI (`gh`)

The helper needs an authenticated `gh` CLI:

```bash
gh auth login
gh auth status
```

- The `repo` scope is enough for status, logs, and artifact downloads.
- If you will push changes to `.github/workflows/**`, add the `workflow` scope:

  ```bash
  gh auth refresh --scopes workflow
  ```

- Authenticate once per machine/account. Keep tokens in the gh configuration or
  environment; **never** commit them to this repository.
- For `git push`, configure a Git credential helper (for example
  `gh auth setup-git`) or let Git use your normal credentials.

### Sandboxed agent shells

`gh` keeps auth and cache under the home directory. In a sandbox that cannot
write there, point the helper at writable locations:

```bash
export GH_BIN=/path/to/gh                  # optional alternate executable
export GH_CONFIG_DIR=/path/to/gh-config    # where gh stored auth; keep it outside the repo
export XDG_CACHE_HOME="$PWD/.artifacts/gh-cache"
```

`.artifacts/` is ignored by Git. Verify with `scripts/ci-macos.sh status`.

## 2. Everyday loop

1. Read `docs/architecture.md` and the relevant source.
2. Make the change. Put testable logic in `Core/` and add tests under
   `Core/Tests/AppCoreTests`; keep SwiftUI/AppKit in `App/Sources`.
3. Commit, push a branch or open a pull request. `.github/workflows/ci.yml`
   triggers automatically. Do not attempt a local macOS build.
4. Wait for CI with a bounded timeout:

   ```bash
   scripts/ci-macos.sh wait --timeout 900
   ```

   It exits `0` on success, `1` when CI failed, and `2` on timeout/error.
5. On failure, get a short diagnosis and the full log path:

   ```bash
   scripts/ci-macos.sh logs
   ```

   Fix the first real error, push again, repeat.
6. On success, download the app:

   ```bash
   scripts/ci-macos.sh artifact
   ```

7. Before calling a release verified, run the artifact on the macOS 13 Mac
   (see §6). CI runs on macOS 26 only.

## 3. CI helper reference

`scripts/ci-macos.sh` is read-only with respect to GitHub and never builds
locally. Run it inside the repository or pass `--repo`.

| Command | What it does |
|---|---|
| `status` | Prints the latest run of `ci.yml`: run ID, status, conclusion, URL |
| `wait` | Polls until complete or timeout; prints the final conclusion and URL |
| `logs` | For a failed run: saves failed-step logs and prints a bounded summary |
| `artifact` | Downloads the universal app artifact and prints the zip path |
| `help` | Usage |

Options (valid with any command):

| Option | Meaning |
|---|---|
| `--repo OWNER/NAME` | Override the repository detected from the checkout |
| `--run ID` | Use a specific run instead of the latest |
| `--timeout SECONDS` | `wait` timeout (default 900) |
| `--interval SECONDS` | `wait` poll interval (default 15) |
| `--dest DIR` | Artifact destination (default `.artifacts/download/<run>`) |

Environment variables:

| Variable | Meaning |
|---|---|
| `GH_BIN` | gh executable (default `gh`) |
| `CI_WORKFLOW` | Workflow file name (default `ci.yml`) |
| `CI_ARTIFACT_PATTERN` | Artifact name pattern (default `MacSwiftUITemplate-universal-*`) |
| `XDG_CACHE_HOME` | Writable cache location when `~/.cache/gh` is unavailable |

Examples:

```bash
scripts/ci-macos.sh status
scripts/ci-macos.sh wait --timeout 600
scripts/ci-macos.sh logs --run 123456789
scripts/ci-macos.sh artifact --run 123456789 --dest /tmp/app-artifact
```

Outputs are written under `.artifacts/` (ignored by Git):

- failed log: `.artifacts/ci/run-<id>-failed.log`
- bounded error summary: `.artifacts/ci/run-<id>-summary.txt`
- downloaded artifact: `.artifacts/download/<run>/.../<app>.zip`

`wait` retries transient gh/API errors until the timeout. A timeout or invalid
run exits `2`; a failed CI run exits `1`. `logs` on a run still in progress exits
`2` and prints the command to wait first.

Without the helper, the equivalent manual commands are:

```bash
gh run list --workflow ci.yml --limit 5
gh run view <run-id> --log-failed
gh run download <run-id> -n "MacSwiftUITemplate-universal-<sha>"
```

## 4. Skill reference

- **DSH:** `.dsh/skills/macos-swiftui-build/SKILL.md` (name
  `macos-swiftui-build`). It is a project skill, loaded from the repository
  root, and contains the hard rules, loop, artifact acceptance, and Ventura
  checklist.
- **Other agents:** read `AGENTS.md` first; it is the cross-agent entry point.
  Then read `docs/ci.md` and `docs/architecture.md`.
- The skill is instructions only. It adds no tools and does not enforce rules;
  the CI workflow and scripts are the enforcement. Update the skill whenever
  the loop, helper commands, or guardrails change.

## 5. What CI checks

| Job | Runner | Checks |
|---|---|---|
| `verify (arm64)` | `macos-26` | XcodeGen, `AppCore` tests, app build |
| `verify (x86_64)` | `macos-26-intel` | the same on Intel |
| `package` | `macos-26`, after both verifies | universal archive, ad-hoc sign, `lipo`, min OS 13.0, `codesign --verify`, zip + upload |

The artifact is kept for 14 days. Standard hosted runners are free for public
repositories; private repositories consume included compute credit. See
`docs/ci.md` for details and cost notes.

## 6. Ventura 13 manual acceptance

CI tests macOS 26, so an app that only passes CI is not yet verified for the
macOS 13 minimum. On the target MacBook (macOS 13.7.8):

1. Download the artifact, unzip it, and move the app to `/Applications`.
2. First launch: right-click the app → **Open** (macOS 13/14), or **System
   Settings → Privacy & Security → Open Anyway** (macOS 15+).
3. After it has opened once via Finder, launch from Terminal with:

   ```bash
   open -a "/Applications/MacSwiftUITemplate.app"
   ```

4. `xattr -dr com.apple.quarantine "/Applications/MacSwiftUITemplate.app"` is
   optional and only works against the real app path. There is no `xapp`
   command on macOS.
5. Smoke-test the window and main flow, then record the result. Only then is a
   release verified for macOS 13.

## 7. Rules

- Build, test, and package only in CI; do not run macOS builds on Linux or on
  the MacBook.
- Keep the deployment target at 13.0, the app universal (arm64 + x86_64), and
  ad-hoc signed. No notarization, Developer ID, App Store, or paid entitlements.
- Never add a self-hosted runner to a public repository.
- Never commit tokens or credentials, or print them in logs.
- Do not change the workflow, signing, runner images, XcodeGen pin, bundle ID,
  or deployment target without the owner's approval.
- Keep `AppCore` free of SwiftUI/AppKit; UI belongs in `App/Sources`.
- Report the run URL, job results, artifact name, tests that actually ran, and
  any manual step still unverified.

## 8. Troubleshooting

| Symptom | Fix |
|---|---|
| `gh CLI not found` | Install GitHub CLI, run `gh auth login`, or set `GH_BIN` |
| `mkdir ~/.cache/gh: permission denied` | Set `XDG_CACHE_HOME` to a writable directory such as `.artifacts/gh-cache` |
| `no run found for workflow 'ci.yml'` | Push a commit or run the workflow manually; check `--repo` and `CI_WORKFLOW` |
| `run ... is still in_progress` | Wait first: `scripts/ci-macos.sh wait --run <id>` |
| `timed out` | The runner may be slow or stuck. Check the run URL; cancel/rerun if the job is hung |
| `artifact download failed` | The run must be complete and successful; check the run URL |
| Gatekeeper blocks the app | Use Finder right-click → Open once; then `open -a` works |
| Skill missing in DSH | Start the session at the repository root; check `SKILL.md` frontmatter |

## 9. File map

```text
.github/workflows/ci.yml          CI jobs and artifact upload
scripts/verify.sh                 generate project, test Core, build app
scripts/package.sh                universal archive, ad-hoc sign, verify, zip
scripts/ci-macos.sh               agent helper (this guide)
.dsh/skills/macos-swiftui-build/  DSH project skill
AGENTS.md                         cross-agent entry point
docs/ci.md                        CI details, Gatekeeper, cost notes
docs/architecture.md              decisions and layout
docs/agent-guide.md               this guide
```

## 10. Extending

Keep build logic in `scripts/` and CI. If a structured tool or panel is later
needed, wrap the same commands in a thin DSH plugin or an MCP server for
multiple agent clients; do not duplicate build rules in the extension. The
current setup (skill + helper) is the supported default.
