<h1 align="center">Lightpanda Windows</h1>
<p align="center">
  <strong>Native Windows (x86_64) port of the Lightpanda headless browser — built for AI agents, MCP, Playwright, and Puppeteer.</strong><br>
  Standalone <code>lightpanda.exe</code> with V8 JavaScript execution, BoringSSL TLS, Winsock2/WSAPoll CDP server, and built-in MCP server. No WSL2 or Docker required.
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-AGPL--3.0--only-blue.svg" alt="License: AGPL-3.0-only"></a>
  <a href="https://github.com/thuan2802826/lightpanda-windows/releases"><img src="https://img.shields.io/github/v/release/thuan2802826/lightpanda-windows" alt="Releases"></a>
</p>

---

## Quick Start (Windows x86_64)

Download `lightpanda.exe` (or `lightpanda-windows-x86_64.zip`) from the [Releases](https://github.com/thuan2802826/lightpanda-windows/releases) page, then run:

```powershell
.\lightpanda.exe version
.\lightpanda.exe --help
```

### 1. Connect Playwright / Puppeteer via CDP (`serve`)

Start the Chrome DevTools Protocol (CDP) WebSocket server:

```powershell
.\lightpanda.exe serve --host 127.0.0.1 --port 9222
```

Connect from **Playwright** (Node.js / Python):

```js
import { chromium } from 'playwright';

const browser = await chromium.connectOverCDP('http://127.0.0.1:9222');
const context = await browser.newContext();
const page = await context.newPage();
await page.goto('https://example.com');
console.log(await page.title());
await browser.close();
```

Connect from **Puppeteer**:

```js
import puppeteer from 'puppeteer-core';

const browser = await puppeteer.connect({
  browserWSEndpoint: 'ws://127.0.0.1:9222/',
});
const page = await browser.newPage();
await page.goto('https://example.com');
console.log(await page.title());
await browser.close();
```

### 2. Connect AI Agents via MCP (`mcp`)

Lightpanda includes a built-in [Model Context Protocol (MCP)](https://modelcontextprotocol.io) server (`goto`, `markdown`, `html`, `tree`, `click`, `fill`, `evaluate`, `extract`, `screenshot`, etc.):

```json
{
  "mcpServers": {
    "lightpanda": {
      "command": "C:\\path\\to\\lightpanda.exe",
      "args": ["mcp"]
    }
  }
}
```

List all available MCP tools:

```powershell
.\lightpanda.exe mcp --list-tools
```

### 3. CLI Fetch (HTML / Markdown / Semantic Tree / PDF / PNG)

```powershell
.\lightpanda.exe fetch --dump html https://example.com
.\lightpanda.exe fetch --dump markdown https://example.com
```

---

## Windows Port Architecture

This project is an independent Windows port forked from [lightpanda-io/browser](https://github.com/lightpanda-io/browser). Key Windows adaptations:

- **Networking & Event Loop (`src/sys/net.zig`, `src/server/Server.zig`, `src/server/Link.zig`, `src/mcp/HttpServer.zig`):** Winsock2 (`ws2_32`) wrappers, `WSAPollEngine` replacing Linux `epoll`/macOS `kqueue`, loopback `socketpairLoopback`, and `INVALID_SOCKET` sentinel handling.
- **libcurl & TLS (`build.zig`, `src/sys/libcurl.zig`, `src/network/http.zig`, `src/network/Certificates.zig`):** `CURL_GLOBAL_WIN32` (`WSAStartup`), 64-bit `CurlOffT` / `SIZEOF_CURL_SOCKET_T`, `-DNGHTTP2_STATICLIB`, BoringSSL `NOCRYPT` + `OPENSSL_NO_ASM`, and Windows system certificate store scanning via `std.crypto.Certificate.Bundle`.
- **V8 Prebuilt & MSVC ABI Shim (`src/win_v8_shim.cpp`, `thuan2802826/zig-v8-fork` `win-v0.6.4`):** Prebuilt monolithic Windows V8 (`c_v8.lib`) paired with `win_v8_shim.cpp` and `api-ms-win-core-synch-l1-2-0` (`WaitOnAddress`) for `x86_64-windows-gnu` linking.
- **Windows Runtime & Platform Shims (`src/App.zig`, `src/Sighandler.zig`, `src/browser/js/Platform.zig`, `src/datetime.zig`, `src/browser/tools/marshal.zig`, `src/agent/`):** `SetConsoleCtrlHandler`, `%LOCALAPPDATA%`, `_putenv_s`, `_localtime64_s` + `_get_timezone`/`_get_dstbias`, `GetEnvironmentStringsW`, and `std.Io` console I/O.
- **Portable CPU Baseline:** Built with `-Dcpu=x86_64` so binaries run across Intel/AMD x86_64 CPUs without requiring AVX-512.

---

## Building from Source on Windows

Prerequisites on Windows x86_64:
- **Zig `0.17.0`**
- **Rust** (`stable` with `x86_64-pc-windows-gnu` target)
- **Visual Studio Build Tools** (`cl.exe` + Windows SDK, for `src/win_v8_shim.cpp`)
- **Prebuilt Windows V8** (`libc_v8_15.5.35.13_windows_x86_64.lib` from [`thuan2802826/zig-v8-fork` `win-v0.6.4`](https://github.com/thuan2802826/zig-v8-fork/releases/tag/win-v0.6.4))

See [`.github/workflows/windows-build.yml`](.github/workflows/windows-build.yml) for the exact reproducible CI build steps, or run:

```powershell
zig build "-Dprebuilt_v8_path=v8/c_v8.lib" "-Doptimize=ReleaseSafe" "-Dcpu=x86_64" --summary all
```

---

## License & Attribution

Licensed under **AGPL-3.0-only** ([LICENSE](LICENSE) / [LICENSING.md](LICENSING.md)).

- Upstream browser engine & copyright: **Lightpanda (`Selecy SAS`)** — https://github.com/lightpanda-io/browser
- Windows port & packaging: maintained in this repository under the same **AGPL-3.0-only** license.
