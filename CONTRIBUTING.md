# Contributing to Lightpanda Windows

Contributions, Windows compatibility fixes, and bug reports are welcome via GitHub Issues and Pull Requests on `thuan2802826/lightpanda-windows`.

## Development Checks

- Formatting check (LF line endings): `zig fmt --check src build.zig build.zig.zon`
- Syntax check: `zig ast-check` on modified `.zig` files
- Build on Windows (`x86_64`, matching `.github/workflows/windows-build.yml`):

```powershell
zig build "-Dprebuilt_v8_path=v8/c_v8.lib" "-Doptimize=ReleaseSafe" "-Dcpu=x86_64" --summary all
```

## License

All contributions to this repository are licensed under **AGPL-3.0-only** ([LICENSE](LICENSE)).
