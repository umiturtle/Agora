# Agora

PureZig 0.17.1 **generic UI common core** & frozen Wave 0 ABI contracts shared by [Zelos](https://github.com/umiturtle/Zelos) (PureZig + SDL3 GPU UI engine) and other downstream Zig UI engines.

Agora is intentionally domain-agnostic: no SDL3, no libc, and no application-specific types. Consumers map their own pipelines onto `QuadKind.custom_a` / `custom_b`.

## Modules

| Module | Root | Imports | Purpose |
| :--- | :--- | :--- | :--- |
| `agora_core` | `src/core/root.zig` | `std`, `builtin` | Six modules: `gpu_abi`, `test_harness`, `handle_pool`, `queue`, `geometry`, and `owned_bytes` |
| `agora` | `src/root.zig` | `agora_core` | Public facade: `agora.core`, `agora.version` |

Both are built with `link_libc = false`. Shared toolchain policy lives in [`scripts/boundaries.json`](scripts/boundaries.json); the scripts read this per-repository DAG/size/token config, and `.github/actions/setup-zig` plus `.github/actions/publish-summary` provide reusable CI setup and reporting. CI runs fast static checks alongside the three-OS build/test matrix. See [docs/architecture/00-overview.md](docs/architecture/00-overview.md) and [ADR 0001](docs/decisions/0001-wave0-agora-core.md) and [ADR 0002](docs/decisions/0002-shared-primitives-extraction.md).

## Using from another package

```zig
// build.zig of a consumer
const agora = b.dependency("agora", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("agora", agora.module("agora"));
```

## Quick start

```bash
./zigw quick-test          # bootstrap Zig 0.17.1 if needed, then direct `zig test` (no build runner)
./zigw full-test           # Debug + ReleaseFast + ReleaseSmall
./zigw build bench -Doptimize=ReleaseFast  # simulate 1,000 frames at 120Hz without heap allocation
bash scripts/gate.sh       # full quality gate (must print ALL GATES PASSED)
bash scripts/status.sh     # jj/git status + active task radar
```

The Linux CI benchmark reports the simulated quad rate and a checksum of the sorted draw records. It fails on allocation attempts after warm-up; measured timing is informational only.

## Issue-driven workflow and independent review

1. Start every change from an existing GitHub issue; write observable acceptance criteria and exclusions.
2. Create one task shard from [the task template](docs/tasks/TEMPLATE.md) and record the issue, status, branch, scope, author, and a distinct reviewer.
3. Work on the corresponding Gitflow branch, update the shard, and run `bash scripts/gate.sh` before requesting review.
4. A reviewer other than the author independently checks issue criteria, generic-core boundaries, ABI impact, and test results. Address findings before merge; feature and worker PRs target `develop`.
5. Move completed shards into `docs/tasks/archive/`.

## Governance

- [AGENTS.md](AGENTS.md) / [CLAUDE.md](CLAUDE.md): agent rules — Issue-Driven Development, Cross-Review (Author != Reviewer), Jujutsu + Gitflow, sharded tasks, 800-line limit.
- [docs/ZIG_017_CHEATSHEET.md](docs/ZIG_017_CHEATSHEET.md): mandatory Zig 0.17.1 syntax.

## License

[MIT](LICENSE)
