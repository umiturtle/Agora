# ADR 0002: Extract shared domain-agnostic primitives and toolchain

- **Status**: accepted
- **Date**: 2026-12-03

## Context

Agora, Zelos, and ZigguraTs need equivalent foundational containers, geometry/ownership helpers, and repository checks without importing one another's application domains. Duplicated build and CI policies drift, while those primitives must retain allocation and ABI guarantees.

## Decision

1. Add the generational handle pool, ring queue, logical/physical geometry and color helpers, and owned byte-slice wrapper as independent Agora core modules.
2. Re-export the six core modules through `agora_core`; preserve the frozen `gpu_abi` contract and backwards-compatible color hex parser names.
3. Use `ZeroAllocGuard` tests to verify warmed steady-state operations do not allocate.
4. Make `scripts/boundaries.json` the repository-specific source for source-size limits, module DAG, and forbidden domain tokens. The shared Python checkers use safe defaults if no config exists.
5. Provide reusable GitHub composite actions for Zig setup/build caching and check-run summaries, plus a fast static CI job before/alongside platform builds.

## Consequences

- Consumers can share small, dependency-free primitives without adding platform or application dependencies to Agora.
- Repository-specific policy changes require editing the JSON config rather than forking shared check scripts.
- Color and handle behavior stays compatibility-oriented, while GPU ABI changes remain out of scope.
- Cross-repository adoption can copy the scripts/actions and customize only the local policy config.
