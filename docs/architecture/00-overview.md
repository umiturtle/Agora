# Agora Architecture Overview

Agora is the pure, domain-agnostic UI common core consumed by Zelos and other Zig UI engines.

## Module DAG (unidirectional)

```text
consumer (Zelos, ...) ──> agora (src/root.zig) ──> agora_core (src/core/root.zig) ──> std / builtin
```

| Module | May import |
| :--- | :--- |
| `agora_core` (`src/core/`) | `std`, `builtin`, sibling `.zig` files |
| `agora` (`src/root.zig`) | `std`, `builtin`, `agora_core` |

Enforced by [`scripts/check_boundaries.py`](../../scripts/check_boundaries.py) and [`scripts/lint_zig017.py`](../../scripts/lint_zig017.py). Both modules build with `link_libc = false`.

## GPU ABI (`src/core/gpu_abi.zig`, frozen)

| Type | Size | Binding | Notes |
| :--- | :--- | :--- | :--- |
| `QuadInstance` | 64 B | Set 0, Binding 0 | one cache line; `flags = QuadFlags.raw()` at offset 52 |
| `ClipRect` | 16 B | Set 0, Binding 1 | `x0, y0, x1, y1` |
| `VertexUniforms` | 32 B | Set 1, Binding 0 | viewport, density, time |
| `FragmentUniforms` | 32 B | Set 3, Binding 0 | sRGB encode, color matrix, AA |
| `QuadFlags` | 4 B | — | `kind:u4`, border/shadow/opaque bits |
| `AlphaDrawKey` | 8 B | — | `layer:u8 | seq:u32 | pad:u20 | pipeline:u4` (MSB→LSB) |

`QuadKind`: `solid_sdf=0`, `glyph_alpha=1`, `rgba_image=2`, `custom_a=3`, `custom_b=4`. Consumers map their own pipelines onto `custom_*`.

`AlphaDrawKey.sortValue()` sorts by layer, then submission sequence, then pipeline, so Painter's Algorithm ordering survives pipeline batching.

## Shared core modules

The six core modules are exported from `src/core/root.zig` and remain std/builtin-only:

| Module | Responsibility |
| :--- | :--- |
| `gpu_abi` | Frozen GPU-facing layouts and enums. |
| `test_harness` | `ZeroAllocGuard` for proving allocation-free steady states. |
| `handle_pool` | Strongly typed generational handles and reusable slots. |
| `queue` | Thread-safe bounded/growable ring queue. |
| `geometry` | Logical/physical coordinate types and color packing. |
| `owned_bytes` | Explicit byte-slice ownership and generic C callback bridge. |

`ZeroAllocGuard` rejects `alloc` and growing `resize`/`remap` while still permitting `free` and shrinking. The handle pool, queue, ownership helpers, and facade integration include guarded steady-state tests.

## Shared toolchain

`scripts/boundaries.json` configures the maximum source size, module DAG, and forbidden domain tokens for both Python lint/check scripts. The scripts can be reused across Agora, Zelos, and ZigguraTs by changing that repository config. The GitHub composite actions under `.github/actions/` share Zig 0.17.1 setup/build-cache behavior and Check Run summary publishing; `./zigw quick-test` runs direct `zig test` (no build runner); `./zigw full-test` runs `zig build test` across Debug/ReleaseFast/ReleaseSmall. CI runs a fast `ci-static` job alongside Linux, macOS, and Windows build/test jobs.

## Quality gate

[`scripts/gate.sh`](../../scripts/gate.sh): lint → boundaries → docs → gitflow self-test → `zig fmt --check` → `zig build test` → optional `spirv-val`.
