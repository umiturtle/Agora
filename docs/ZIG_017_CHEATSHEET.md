# Zig 0.17.1 厳守チートシート（全ワーカー共通注入）

| 禁止（旧構文） | 正解（Zig 0.17.1） |
| :--- | :--- |
| `@cImport` / `b.addTranslateC` | `extern "c"` 最小宣言（コールド+50sペナルティ回避） |
| `std.fmt.allocPrint` / `bufPrint` | `allocator.print(...)` / `std.mem.print(&buf, ...)` |
| `std.heap.DebugAllocator` | `std.heap.SafeAllocator`（`deinit()` はリーク件数 `usize`） |
| `std.heap.stackFallback` | `std.heap.BufferFirstAllocator` |
| `@typeInfo(T).@"struct".fields` | SoA化: `.field_names`, `.field_types`, `.field_attrs` |
| `.initEmpty()` | 型宣言 + `.empty` リテラル |
| `ArrayList.getLastOrNull()` | `list.last()` |
| `builtin.mode == .Debug` | `builtin.optimize == .debug`（`std.lang.Optimize`） |
| `std.builtin` / `std.gpu` | `std.lang` / `std.spirv` |
| `[1]T{v} ** N` | `@splat(v)` |
| `@intFromEnum` / `@enumFromInt` | `@backingInt` / `@fromBackingInt` |
| `extern struct` への `@bitCast` | `@ptrCast` または `extern union` |
| `errdefer \|err\|` | `catch \|err\| { ... return err; }` |
| `build.zig` の `makeFn` / `b.args` | `b.addRunArtifact` ＋ `run.addPassthruArgs()` |
| `std.Io.Evented` | `std.Io.Threaded` 固定（0.17.1 LinuxでEventedビルド不可） |

## Agora-specific notes

- All rules above are enforced mechanically by [`scripts/lint_zig017.py`](../scripts/lint_zig017.py) (run by `scripts/gate.sh`).
- `build.zig` explicitly strips `.small` and `.fast` builds and disables unwind tables only for non-Windows `.small` builds (lowercase `std.lang.Optimize` tags). Otherwise, it leaves those options at Zig defaults.
- `zig build` / `-Doptimize=` on the CLI still accept `Debug`, `ReleaseFast`, `ReleaseSmall`.
- The first `zig build` on a cold cache compiles the build runner and can take minutes; subsequent runs are seconds.
