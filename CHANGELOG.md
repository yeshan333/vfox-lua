# Changelog / 变更日志

## 1.5.1 (2026-12-30)

### Security

- On Linux and macOS, the plugin verifies the LuaRocks archive against a bundled SHA-256 before extraction. If the latest release lookup fails or the plugin has no checksum for that release, it selects LuaRocks `3.13.0` and verifies it instead.
- If verification fails or neither `sha256sum` nor `shasum` is available, the plugin warns and skips LuaRocks. Lua remains usable.
- The Lua source installer ignores malformed version entries and rejects duplicate checksums for the same version.

### 安全修复

- 在 Linux 和 macOS 上，插件会在解压 LuaRocks 之前核对内置的 SHA-256 校验值。如果查询最新版失败，或插件没有该版本的校验值，就改用 LuaRocks `3.13.0` 并校验其压缩包。
- 如果校验失败，或系统既没有 `sha256sum` 也没有 `shasum`，插件会发出警告并跳过 LuaRocks，Lua 仍可正常使用。
- 从源码安装 Lua 时，插件会忽略格式有误的版本条目，拒绝同一版本的重复校验记录。

[Earlier releases / 历史版本](https://github.com/yeshan333/vfox-lua/releases)
