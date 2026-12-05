# LOADOUT on the forge lane (adopt proof)

## Goal
Prove ed-loadout's forge lane end to end (build, survey, PR) and make its CLAUDE.md describe the forge as the record.

## Non-goals
No app code change. No release (the release kind is proven on the first release Graham asks for).

## Context
- Adopted 2026-12-05 with `bts-template tools/forge-new-repo.sh --adopt --stack win-desktop-forge`; FLIPPED += ed-loadout; GitHub build, code-wave, claude, verify-win disabled; `release.yml` (v* tag -> LOADOUT_Setup.exe on a GitHub Release) left enabled as the release handoff.
- `CLAUDE.md:20-21` release path; `CLAUDE.md:51-54` "Running as the GitHub Action".
- Lane config: `.gitea/forge-lane.env` (ported from the GitHub BTS_* variables).

## Acceptance criteria
- [ ] C1 `CLAUDE.md` gains "Running headless (forge code-wave)" (text from bts-template `core/CLAUDE.md`, forge.ps1 variant), and the GitHub-Action section becomes "Legacy GitHub lane (retired for this repo)". Gate: diff.
- [ ] C2 `CLAUDE.md` release item: the forge release kind pushes main + the v* tag to the forge then GitHub; GitHub `release.yml` builds and attaches the installer; GitHub is a force-mirror of forge main. Gate: diff.
- [ ] C3 Full BUILD_CMD passes. Gate: wave log (ship.log ends `=== VERIFY OK (no release) ===`).
- [ ] C4 The survey runs once and passes (`=== SURVEY OK ===`, `ui/survey-<slug>` on the forge with captures). Gate: the workflow's own survey check.

## Stop-and-ask if
The build or survey fails for a reason outside CLAUDE.md (that is a lane bug: report it, change nothing else).

## Model
claude-opus-5-5.
