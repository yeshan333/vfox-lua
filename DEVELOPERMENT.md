# Developer Guide

## End-to-end installation tests

The E2E workflow builds the latest commit on vfox's `main` branch for every run
and prints the tested commit SHA in the build log. It tests real installs on
Linux, macOS and Windows, plus mise on Linux and macOS. It installs the checked-out
plugin, so the PR's actual contents are tested. CI also covers Windows LuaBinaries,
LuaRocks opt-out, project version selection and static library linking.

Lua specifications use Busted and run against the installed SDK through `vfox exec`
or `mise exec`. The specifications verify the requested Lua version, compilation
and execution of bytecode, and loading a native LuaRocks module. On Unix, run:

```shell
export LUA_VERSION=5.4.7
vfox exec "lua@$LUA_VERSION" -- luarocks install busted
vfox exec "lua@$LUA_VERSION" -- busted --verbose spec/e2e

# For a Lua SDK installed through mise:
mise exec -- luarocks install busted
mise exec -- busted --verbose spec/e2e
```

Windows installation and LuaRocks opt-out scenarios use command-line E2E checks,
since those installations do not include LuaRocks.

Use a disposable runner or VM when reproducing the installation steps from
`.github/workflows/e2e_test.yaml`.

## Offline hook tests

`vfox plugin test .` runs the Lua assertions in `tests/`. It uses the plugin
loader and does not install Lua. The E2E workflow runs it for Lua 5.4.7 on
Linux, macOS and Windows. The command comes from current vfox; an older vfox
binary cannot run these files.

The `files` helper uses native `fs.copy`/`fs.remove` on vfox and keeps a fallback for
mise, which does not yet provide `fs`. mise's Lua 5.1 async functions cannot yield
through `pcall`, so its HTTP `try_get`/`try_download_file` APIs return errors directly.
Optional LuaRocks extraction uses a quoted `tar` fallback on mise; vfox uses its
native archive library. Both extract into a dedicated source directory.

## Updating the LuaRocks checksum

`archive_sha256` in `lib/luarocks.lua` pins the compressed GitHub tag archive, not
an unpacked directory or a release asset. The [v3.13.0 archive](https://github.com/luarocks/luarocks/archive/refs/tags/v3.13.0.tar.gz)
was checked against the [tag's commit](https://github.com/luarocks/luarocks/commit/3421bedc2ce2b64e79530bb97497531b014899a8).
The release has no asset digest; the pin is the SHA-256 of the verified archive.

Before adding or replacing a pin, resolve the upstream tag to a commit and compare
the archive's paths, contents and executable bits with that commit's Git tree.
Hash the exact `.tar.gz` with `sha256sum` or `shasum -a 256`. Do not take a digest
from `latest` or a mirror. Keep `fallback_version` pinned and compatible with the
Lua test matrix. Update and run `vfox plugin test --file tests/luarocks_integrity_test.lua .`
to check that a failed verification stops both extraction and the build.

## Releasing the plugin

After changes are merged, open **Actions → Plugin → Run workflow** on `main` and
enter a stable plugin version without `v`, for example `1.4.0`. The shared workflow
updates `PLUGIN.version`, creates the version commit and tag, and publishes the
plugin ZIP and manifest in this repository using `GITHUB_TOKEN`.

```shell
gh workflow run publish.yaml --repo yeshan333/vfox-lua --ref main -f version=1.4.0
```

Pull requests run package checks only; their titles do not trigger publication.
Existing `vX.Y.Z` tag pushes remain supported when `PLUGIN.version` matches the tag.
If publication fails, rerun the original failed job to resume the same release.

The caller follows the shared `@v1` workflows. See the
[public release documentation](https://github.com/version-fox/plugin-manifest-action)
for package contents, repository permissions and failure recovery.

## Lua in Windows

```powershell
❯ dumpbin.exe /dependents .\bin\lua.exe
Microsoft (R) COFF/PE Dumper Version 14.40.33811.0
Copyright (C) Microsoft Corporation.  All rights reserved.


Dump of file .\bin\lua.exe

File Type: EXECUTABLE IMAGE

  Image has the following dependencies:

    KERNEL32.dll
    msvcrt.dll
    lua54.dll

  Summary

        1000 .bss
        1000 .data
        1000 .idata
        1000 .pdata
        2000 .rdata
        1000 .reloc
        1000 .rsrc
        9000 .text
        1000 .tls
        1000 .xdata

> dumpbin.exe /dependents .\bin\luac.exe
Microsoft (R) COFF/PE Dumper Version 14.40.33811.0
Copyright (C) Microsoft Corporation.  All rights reserved.


Dump of file .\bin\luac.exe

File Type: EXECUTABLE IMAGE

  Image has the following dependencies:

    KERNEL32.dll
    msvcrt.dll

  Summary

        1000 .bss
        1000 .data
        5000 .debug_abbrev
        1000 .debug_aranges
        2000 .debug_frame
       19000 .debug_info
        C000 .debug_line
        3000 .debug_line_str
        E000 .debug_loclists
        1000 .debug_rnglists
        1000 .debug_str
        1000 .edata
        1000 .idata
        2000 .pdata
        6000 .rdata
        1000 .reloc
        1000 .rsrc
       2D000 .text
        1000 .tls
        2000 .xdata
```

## GitHub Pages

The site lives in `website/`. A shared HTML template and matching Chinese/English
message files produce `/vfox-lua/` and `/vfox-lua/en/`. Python's standard library
builds the site; no package install, API key or remote generation is required.

```shell
python3 website/build.py --output /tmp/vfox-lua-site
python3 -m http.server 8080 --directory /tmp/vfox-lua-site
```

Open `http://localhost:8080/` or `/en/`. The builder checks translation keys and
reads the plugin version, minimum runtime and Windows binary versions from source.
Use `--base-url` to set the canonical URL for another deployment.

The Pages workflow validates pull requests and deploys `main`. A successful Plugin
publication, through a tag or manual dispatch, refreshes the page from the latest `main`, including the version commit
created by the release tool. The original iFlow homepage workflow has been removed.
