# Copilot instructions

Rules for editing this `PKGBUILD`. `AGENTS.md` carries the mental model and the pitfalls index; read it before changing knob behaviour.

## Files

- `PKGBUILD` — knob block, `source[]`/`b2sums`, `prepare()` (config writes), `build()`/`package()`.
- `config` — base kernel config, default-profile ground truth; every byte change requires a `b2sums` update.
- `config-<ver>-<pkgbase>` — resolved-config snapshots from past builds (evidence, not input).
- `dkms-clang.patch` — always-applied patch for out-of-tree DKMS modules.
- `tools/pgo/pgo-in-one-go.sh` — one-phase-at-a-time PGO orchestrator; `tools/pgo/realworld-workload.sh` — default workload driver.

## Editing a knob

1. Declare it as `: "${_knob:=default}"`; yes/no knobs enable only on the exact string `yes`; enum knobs name their accepted values and `_die` on anything else.
2. Capture explicitness before the default lands when the knob must tell "unset" from "set to default".
3. Write with `scripts/config` and inspect the resolved `.config`.
4. For a Kconfig choice, check the winner and confirm that competitors are unset.
5. Never name a patch-added or variant-gated symbol; check `grep -n "config SYM" Kconfig*` in the extracted tree first.
6. Defaults must preserve today's shipped behaviour unless the caller opts in.

## Editing `config`

- Convert `=m` to `# CONFIG_X is not set` in place; never delete lines (line count is part of the diff signal).
- Rewrite the positional `b2sums` entry with `b2sum config`.
- Re-run `makepkg --nobuild` and read the resolved `.config`, not `config`: Kconfig silently deletes writes whose dependencies are unmet.

## Verification ladder (stop at the first red)

1. `bash -n PKGBUILD` and `bash -n tools/pgo/pgo-in-one-go.sh` and `bash -n tools/pgo/realworld-workload.sh`
2. `makepkg --printsrcinfo` — diff against `.SRCINFO`
3. `makepkg --nobuild` — runs `prepare()`; inspect the resolved `.config`
4. full `makepkg` when the change reaches flags, patches, or packaging

## Hazards

- `scripts/config` never consults Kconfig: an unknown symbol is a no-op and a gated one is deleted by the next `olddefconfig`.
- `makepkg` re-extracts `src/` on every run; ship kernel fixes as patch files in `source[]`, never as edits to the extracted tree.
- `_rt_patches=yes` drops Rust, THP, ZFS, NUMA balancing and queued rwlocks; `_rt_feature_drops` decides abort versus accept.
- `b2sums` is positional: adding or reordering `source[]` entries shifts every later sum.
- No commit, push, or branch operation without the maintainer's approval; leave changes dirty and never run `git clean`/`restore`/`checkout` here.

## Style

- English, technical, direct; no hard-wrapped prose lines.
- Comments explain *why* a line exists (the failure it prevents), not what it does; every non-obvious exclusion carries its reason and measurement date.
- Quote measured evidence (`V=1` line, resolved symbol value, build log path), not adjectives.
- No host-specific data (paths, hardware, timings) in repo files.
