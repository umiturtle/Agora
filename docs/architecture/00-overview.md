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

## Test harness

`ZeroAllocGuard` wraps any allocator; with `deny_alloc = true` it fails `alloc` and growing `resize`/`remap` while still permitting `free` and shrinking, proving steady-state frames are heap-free.

## Quality gate

[`scripts/gate.sh`](../../scripts/gate.sh): lint → boundaries → docs → gitflow self-test → `zig fmt --check` → `zig build test` → optional `spirv-val`.
