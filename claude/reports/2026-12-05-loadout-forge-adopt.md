# Report: LOADOUT on the forge lane (adopt proof)

Plan: `claude/plans/2026-12-05-loadout-forge-adopt.md`. Branch `code/loadout-forge-adopt` (forge), run headless on the EVO-X2 from the forge code-wave.

## Criteria met

- **C1** `ec3316c`. `CLAUDE.md` gains "## Running headless (forge code-wave)": the bts-template `core/CLAUDE.md` text (origin/main `e8a5baf`), `tools/forge.sh` replaced by `tools/forge.ps1` with its PowerShell flags (`-Title`, `-BodyFile`, `-Head`). "## Running as the GitHub Action" is now "## Legacy GitHub lane (retired for this repo)", with a note that GitHub build, code-wave, claude and verify-win are disabled and only `release.yml` runs there. Gate: `git diff main -- CLAUDE.md`.
- **C2** `bfedc16`. Standing workflow item 5: the forge release kind (`code-wave-forge.yml`, `kind=release`) pushes main and the `v*` tag to the forge, then GitHub; GitHub `release.yml` builds on that tag and attaches `LOADOUT_Setup.exe`; GitHub is a force-mirror of forge main. Checked against the workflow's `rpush` step (forge push, then `git push --atomic origin main refs/tags/<tag>`). Gate: diff.
- **C3** BUILD_CMD at `bfedc16`:
  - `.\ship.ps1 -NoRelease`: `ship.log` ends `=== VERIFY OK (no release) ===` (preceded by `info LOADOUT 0.3.0 built 2026-12-05 01:30Z @ bfedc16`, `home: detected=true profiles=1 selected=NUCBOX_EVO-X2 game=false apply enabled=true`, `uninstalled: ... loadout.exe is gone`).
  - From `rust/` with `LOADOUT_NO_DETECT=1`, `cargo test`: `24 passed; 0 failed` (unit), `40 passed; 0 failed` (integration).
  - `cargo clippy -- -D warnings`: rc 0, no warnings.
- **C4** `.\shots.ps1 -Survey loadout-forge-adopt` at `bfedc16`: `..\transfer\loshots\shots.log` ends `survey loadout-forge-adopt: 15 captures in ...\_shots\uipass\survey-loadout-forge-adopt` / `=== SURVEY OK ===`; `LOADOUT.ini untouched: True`. Pushed alone as forge `ui/survey-loadout-forge-adopt` with `SURVEY_SHA` = `bfedc16431975b7a360a7273342c396e2c6139d5` (ASCII). Everything after that head touches only `claude/**` and `*.md`.

## Criteria not met

None.

## Deviations

- C3 and C4 change no file, so they have no commit of their own; their evidence is above.
- The plan names "text from bts-template `core/CLAUDE.md`". The template's legacy section is "Legacy GitHub lane (unflipped repos)", a generic one; the plan asks for "(retired for this repo)", so this repo keeps its own GitHub-Action text under that heading (past tense on the lead-in) rather than the template's generic list.
- The old GitHub section's item 5 (Windows desktop, survey once per wave, scratch folders under `%TEMP%`, never the real Options dir / `LOADOUT.ini` / an existing install, `cfg(windows)`) is repo-specific and still binds a forge wave, so it is carried into the forge section as item 8.
- Plan date is 2026-12-05; the wave ran 2026-12-04 local (2026-12-05 UTC).

## New issues

None.

## What's left

- Codex check: the workflow runs it after this wave.
- The release kind is proven on the first release Graham asks for (plan Non-goals). OBS-012 (release.yml) stays open until then.
