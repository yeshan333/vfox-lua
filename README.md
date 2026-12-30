<div align="center">

![logo](./assets/vfox-lua-logo.png)

[![E2E tests](https://github.com/yeshan333/vfox-lua/actions/workflows/e2e_test.yaml/badge.svg)](https://github.com/yeshan333/vfox-lua/actions/workflows/e2e_test.yaml)

</div>

# vfox-lua plugin

Lua [vfox](https://github.com/version-fox) plugin. Use the vfox to manage multiple [lua](https://www.lua.org/ftp/) versions on Linux, macOS, and Windows.

## Documentation

[中文](https://shansan.top/vfox-lua/) · [English](https://shansan.top/vfox-lua/en/) · [视频演示](https://shansan.top/vfox-lua/#tour) · [Watch the 42-second demo](https://shansan.top/vfox-lua/en/#tour)

Compare Lua 5.4.7 and 5.3.6 in the same project, then run the example with your own terminal. The [site guide](website/README.md) explains how to update the captions and regenerate the video.

## Requirements

- vfox 1.0.12 or newer (mise remains supported through the compatibility path)
- `vfox link --detect` and the Homebrew or Linuxbrew PATH hint need vfox 1.1.0 or newer
- `vfox include-path` and `vfox lib-path` need vfox 1.1.1 or newer

- macOS / Linux
  - GNU Make
  - ANSI C compiler (gcc or clang)
  - readline development library (`libreadline-dev` on Debian/Ubuntu, `readline` via Homebrew on macOS)
  - `sha256sum` or `shasum` for the optional LuaRocks installation
- Windows (install via [MSYS2](https://www.msys2.org/))
  - GCC compiler
  - Make

Optional on Windows:
- Set `VFOX_LUA_WINDOWS_LUABINARIES=1` to install a prebuilt LuaBinaries package instead of compiling from source
- Supported LuaBinaries versions: `5.5.0`, `5.4.8`, `5.3.6`, `5.2.4`

## Usage

### Install with vfox

```shell
# install plugin
vfox add --source https://github.com/yeshan333/vfox-lua/archive/refs/heads/main.zip lua

# search available versions
vfox search lua

# install a specific version
vfox install lua@5.4.7

# activate
vfox use -g lua@5.4.7
```

For CI, scripts, and IDE commands, use `exec` to run with an explicit Lua version:

```shell
vfox exec lua@5.4.7 -- lua -v
vfox exec lua@5.4.7 -- luarocks --version
```

Pin a project's Lua version with `vfox use -p lua@5.4.7`. vfox records the version in
`.vfox.toml` and creates a stable `.vfox/sdks/lua` path for the project.

`vfox link --detect lua` finds installed PUC-Rio Lua interpreters and asks
before linking them. It skips LuaJIT and vfox-managed installations. For
Homebrew it prefers a matching keg such as `opt/lua` or `opt/lua@5.4` so
activating Lua does not put every Homebrew executable on `PATH`. If a Homebrew
or Linuxbrew Lua shadows the selected version, vfox suggests how to resolve it.

`vfox include-path lua` prints the directory containing `lua.h`, including
layouts such as `include/lua` and `include/lua5.4`. `vfox lib-path lua` prints
the library directory. Each command needs the corresponding development files.
Use the full installed name to query a version without activating it first.

```shell
vfox include-path lua@5.4.7
vfox lib-path lua@5.4.7
```

A `.lua-version` file, as written by asdf-lua and luaenv, selects the project
version. The first non-comment line may be `5.4.7`, `5.4`, `v5.4.7`, or
`lua-5.4.7`. For a prefix like `5.4`, use
`vfox config legacyVersionFile.strategy latest_installed` to resolve it to the
newest installed match before querying paths.

On Windows, you can opt into prebuilt LuaBinaries packages instead of the default MSYS2 source build:

```powershell
$env:VFOX_LUA_WINDOWS_LUABINARIES=1
vfox install lua@5.5.0
vfox use -g lua@5.5.0
lua -v
```

### Install with mise

The vfox-lua plugin can also be used through [mise](https://mise.jdx.dev/), which supports vfox plugins.

```shell
# install the plugin
mise plugin install lua https://github.com/yeshan333/vfox-lua/archive/refs/heads/main.zip

# search available versions
mise ls-remote lua

# install and activate
mise use -g lua@5.4.7

# run lua
lua -v
```

### LuaRocks Integration

LuaRocks is installed alongside Lua by default on Linux and macOS for Lua 5.x+.

```shell
# vfox
vfox install lua@5.4.7

# mise
mise use -g lua@5.4.7
```

By default, the plugin will:

1. Look up the latest LuaRocks release on GitHub or the configured vfox mirror.
   If the lookup fails or the plugin has no pinned SHA-256 for that release, it
   warns and selects the pinned fallback, `3.13.0` (supports Lua 5.5).
2. Download the source archive and verify its SHA-256 against the plugin's pin
   **before extraction**. Mirrors must serve the same archive bytes as GitHub.
3. Build and bootstrap LuaRocks into `<install-dir>/luarocks/`.
4. Add `luarocks` to `PATH` and configure `LUA_INIT` so that installed rocks are
   immediately available.

If verification fails or neither `sha256sum` nor `shasum` is available, the plugin
skips LuaRocks without extracting the archive or running its build scripts. Any
LuaRocks installation failure produces a warning and leaves Lua usable.

Both runtimes use their HTTP libraries and clean up temporary files after success
or failure. vfox uses its native archive library; mise uses `tar`.

With vfox, network timeouts can be configured using:

```shell
vfox config plugin.http.timeout 60s
vfox config plugin.http.downloadTimeout 45m
```

```shell
# verify
luarocks --version

# install a rock
luarocks install luacheck
```

Set `VFOX_LUA_LUAROCKS=0` (or `false`) if you want to skip the LuaRocks install step.

## Notice

1. Make sure build tools (gcc/clang, make) are in your system [`$PATH`](https://superuser.com/questions/284342/what-are-path-and-other-environment-variables-and-how-can-i-set-or-use-them).

2. Lua 5.4+ on Linux/macOS is compiled with readline by default. Install the readline development library before building:
   - Debian/Ubuntu: `sudo apt-get install libreadline-dev`
   - macOS: `brew install readline`

3. On Windows, use `PowerShell` to install Lua.

4. `VFOX_LUA_WINDOWS_LUABINARIES=1` is a Windows-only opt-in. If the requested version is not published by LuaBinaries, the install will fail and you should use the default source-build flow instead. The archive is downloaded from SourceForge's mirror autoselect over HTTPS; checksum verification is currently skipped because the redirected mirrors don't yield a stable hash. Prefer the default source-build flow if you require an integrity check.

## Known Issues

- Lua versions 5.0 and earlier cannot be installed on Linux.
- LuaRocks integration is not available on Windows.

## Acknowledgements

- [Lua](https://www.lua.org/)
- [vfox](https://github.com/version-fox/vfox)
- [LuaRocks](https://luarocks.org/)
- [asdf-lua](https://github.com/Stratus3D/asdf-lua)
