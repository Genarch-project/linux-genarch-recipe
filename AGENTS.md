# AGENTS.md

Last reviewed: 2026-11-18.

## What this repo is

An Arch `PKGBUILD` recipe that builds `linux-genarch` from the tracked `linux-genarch` git branch (7.4-rc line; Clang + ld.lld, ThinLTO by default, AutoFDO and Propeller enabled by default with optional profile inputs), with user-facing Kconfig and build knobs. Every knob is a `_knob=value` variable in `PKGBUILD`; the resolved config is written by `prepare()`.

## Mental model

- `PKGBUILD` — the recipe: knob block with `: "${_knob:=default}"`, `source[]`/`b2sums`, `prepare()` (config writes), `build()`/`package()`.
- `tools/pgo/pgo-in-one-go.sh` + `tools/pgo/realworld-workload.sh` — strictly one-phase-at-a-time bare-metal AutoFDO + Propeller pipeline: profiling kernel → AutoFDO profile → Propeller profiles → production kernel. Reboots and package installation stay with the operator.
- `config` — base kernel config and default-profile ground truth; `config-<ver>-<pkgbase>` snapshots are build evidence, never input.
- `dkms-clang.patch` — always-applied fix for out-of-tree DKMS modules under a Clang kernel.

The scheduler is tree-owned: `SCHED_BORE` and the piece-of-cake idle selector (`SCHED_POC_SELECTOR`) ship in `linux-genarch` (`init/Kconfig`), so there is no scheduler selector and no BORE patch to fetch. `_rt_patches` is the only preemption decision, and `PREEMPT_RT` legitimately costs Rust, THP, ZFS, NUMA balancing and queued rwlocks.

## How to work here

1. Read the pitfalls index below before touching toolchain flags, Kconfig symbols, or the PGO pipeline.
2. Declare knobs in `PKGBUILD` and apply them with `scripts/config`. Inspect the resolved `.config` when validating knob changes.
3. Run `./tests/run.sh` (`--static` + `--nobuild`; add `--knobs` on `PKGBUILD` knob edits) and stop at the first red; escalate to `./tests/qemu-boot.sh` or a full `makepkg` when the change reaches flags, patches, kernel syncs, or packaging.
4. Judge by the built artifact (embedded config, packaged `vmlinuz`), never by exit codes, and state scope plus noise with every measurement.
5. Keep the tree dirty and hand disposition to the owner: no commit, push, or branch operation without explicit approval, and never `git clean`/`restore`/`checkout` here — untracked build artefacts and config snapshots are evidence.

## Rules

- **One writer per mutable state**: ship kernel fixes as patch files in `source[]`/`b2sums` (`makepkg` re-extracts `src/` on every run); never hand-edit the extracted tree, and never run two agents on `PKGBUILD`.
- **Scheduler is tree-owned**: `prepare()` asserts both scheduler symbols exist in `init/Kconfig` before writing them. Do not reintroduce a `_cpusched` enum or a scheduler patch.
- **Persistent boot/panic state lives in Kconfig**, enforced by exact-form invariants (`SYM=n`), never kernel cmdline overrides.
- **Knob defaults preserve shipped behaviour** unless the caller opts in; a new knob defaults to skip-when-unset.
- **Recipe owns kernel flags** (`_kernel_cc_flags`): kbuild never sees `makepkg.conf`. Vet candidates against kernel policy — no `-fno-plt`, no strict-aliasing flip, no PLT/interposition, no fast-math rewrite.
- **Sync `b2sums` on source or config edits**, positionally (`b2sum`/`updpkgsums`), and regenerate `.SRCINFO`.
- **Verify and falsify**: reproduce before fixing, prove a new check red-first, and quote the measured line rather than an adjective.

## Pitfalls index

Mechanisms live in the maintainer's private warehouse; the handle after the arrow names the entry.

- **LLVM 24 flag drift**: `-split-machine-functions` became `-function-splitting=<none|bbsections|all>`; probe `clang -mllvm -help-hidden` and `ld.lld -plugin-opt=…` instead of trusting names → `2026-10-29:toolchain:llvm24-flag-drift`.
- **Kernel-flag safety**: `-fno-plt` is link-fatal (`SIZEOF(.got)==0`); `-Ofast` is deprecated in Clang 24 and fatal under `-Werror` sites → `2026-11-01:build:kernel-flag-safety`.
- **ThinLTO `cc_o_c` prelink**: a bad `KBUILD_LDFLAGS` fails every `CC <file>.o` citing `ld.lld`; reproduce with `make LLVM=1 LLVM_IAS=1 V=1 <obj>` → same entry.
- **RT coupling**: `_rt_patches=yes` forces `PREEMPT_RT`, which drops Rust, THP, ZFS, NUMA balancing and queued rwlocks → `2026-11-06:kernel:rt-coupling`.
- **Kconfig symbol traps**: promptless, choice and hidden-derived symbols make writes silent no-ops; `!SYM` cannot distinguish absent from `n` → `2026-11-06:kconfig:symbol-traps`.
- **Positional `b2sums`** and skip-when-unset `:=` defaults: editing one side of a pair without the other either breaks verification or masks the edit → `2026-11-01:makepkg:recipe-mechanics`.
- **PGO stale objects**: a regenerated profile with unchanged filenames leaves old `.o` files and a ThinLTO `ProfileSummary` mismatch → `2026-11-14:pgo:stale-object-profile-mismatch`.
- **AutoFDO addresses**: `create_llvm_prof` mis-handles `[kernel.kallsyms]_text` and shifts samples; use `llvm-profgen --kernel` → `2026-11-14:pgo:autofdo-address-mapping`.

## Memory

Durable memory for this recipe — lessons, research, feature notes, action logs, plans, decisions, reviews and briefs — lives outside the repo in the maintainer's private warehouse, one directory per recipe. This repo is public, so host-specific facts (machine topology, measurements, build-host paths, timings) stay there and never land here; cite the warehouse entry by handle instead of copying it.
