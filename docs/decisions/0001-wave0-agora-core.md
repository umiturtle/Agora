# ADR 0001: Wave 0 establishes Agora as a pure generic UI core

- **Status**: accepted
- **Date**: 2026-12-03

## Context

Zelos and other Zig UI consumers need a shared, frozen CPU/GPU data ABI and reusable test tooling. The shared library must remain independent of each consuming application's domain, backend, and release cadence.

## Decision

1. Agora contains only domain-agnostic UI data contracts and reusable core primitives; application-specific types remain downstream.
2. Consumer-defined pipeline extensions use reserved generic slots rather than application-named core variants.
3. The library has an `agora_core` module (std/builtin only) and an `agora` facade; both remain libc-free.
4. GPU-facing struct sizes, field order, alignment, enum backing values, and offsets are tested and treated as a frozen contract.
5. Governance uses Jujutsu with Gitflow branch naming, independent cross-review, sharded task records, an 800-line source limit, and Zig 0.17.1 checks.

## Consequences

- An ABI change requires an issue, compatibility rationale, tests, and a distinct reviewer.
- Consumers adapt their own pipelines without application-specific types leaking into Agora.
- Agora and downstream applications can evolve and release independently.
