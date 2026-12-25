local detect = {}

-- PATH is searched first. These directories cover Lua that a package manager
-- installed but did not put first on PATH.
local UNIX_DIRS = {
    "/usr/bin",
    "/usr/local/bin",
    "/opt/homebrew/bin",
    "/home/linuxbrew/.linuxbrew/bin",
}

local function trim(value)
    local result = string.gsub(value, "^%s+", "")
    return string.gsub(result, "%s+$", "")
end

local function normalize(path, windows)
    local result = string.gsub(path, "\\", "/")
    if windows then
        result = string.lower(result)
    end
    return result
end

local function separator_of(path, windows)
    if windows or string.find(path, "\\", 1, true) then
        return "\\"
    end
    return "/"
end

local function join(dir, name)
    local separator = separator_of(dir, false)
    if string.match(dir, "[/\\]$") then
        return dir .. name
    end
    return dir .. separator .. name
end

function detect.candidate_dirs(os_type, getenv)
    local windows = os_type == "windows"
    local separator = windows and ";" or ":"
    local dirs = {}
    for entry in string.gmatch(getenv("PATH") or "", "[^" .. separator .. "]+") do
        local dir = trim((string.gsub(entry, '"', "")))
        if dir ~= "" then
            table.insert(dirs, dir)
        end
    end
    if windows then
        for _, name in ipairs({ "ProgramFiles", "ProgramFiles(x86)" }) do
            local root = getenv(name)
            if root ~= nil and root ~= "" then
                table.insert(dirs, root .. "\\lua")
            end
        end
        local home = getenv("USERPROFILE")
        if home ~= nil and home ~= "" then
            table.insert(dirs, home .. "\\scoop\\apps\\lua\\current")
        end
    else
        for _, dir in ipairs(UNIX_DIRS) do
            table.insert(dirs, dir)
        end
    end
    return dirs
end

local function starts_with_dir(path, root)
    root = string.gsub(root, "/+$", "")
    if path == root then
        return true
    end
    return string.sub(path, 1, #root + 1) == root .. "/"
end

-- Project and session selections live outside VFOX_HOME:
-- `<project>/.vfox/sdks/lua` and `~/.vfox/tmp/<session>/lua`.
-- `sdks/lua-tools` is a different SDK and stays eligible.
local function is_selection_link(normalized)
    local parts = {}
    for part in string.gmatch(normalized, "[^/]+") do
        table.insert(parts, part)
    end
    for i, part in ipairs(parts) do
        if part == ".vfox" or part == ".version-fox" then
            local next_part = parts[i + 1]
            if (next_part == "sdks" or next_part == "cache") and parts[i + 2] == "lua" then
                return true
            end
            if next_part == "tmp" then
                for j = i + 2, #parts do
                    if parts[j] == "lua" then
                        return true
                    end
                end
            end
        end
    end
    return false
end

local function is_managed(dir, os_type, getenv)
    local windows = os_type == "windows"
    local separator = windows and "\\" or "/"
    local normalized = normalize(dir, windows)
    if string.match(normalized, "([^/]+)$") == "shims" then
        return true
    end
    if is_selection_link(normalized) then
        return true
    end
    local vfox_home = getenv("VFOX_HOME")
    if vfox_home == nil or vfox_home == "" then
        local home = getenv(windows and "USERPROFILE" or "HOME")
        if home == nil or home == "" then
            return false
        end
        vfox_home = home .. separator .. ".vfox"
    end
    for _, sub in ipairs({ "sdks", "cache" }) do
        local root = normalize(vfox_home .. separator .. sub .. separator .. "lua", windows)
        if normalized == root or string.sub(normalized, 1, #root + 1) == root .. "/" then
            return true
        end
    end
    return false
end

local function is_homebrew(dir)
    if string.find(dir, "/homebrew/", 1, true)
        or string.find(dir, "linuxbrew", 1, true)
        or string.find(dir, "/Cellar/", 1, true) then
        return true
    end
    for _, prefix in ipairs({
        "/opt/homebrew/opt/lua",
        "/usr/local/opt/lua",
        "/home/linuxbrew/.linuxbrew/opt/lua",
    }) do
        if dir == prefix or string.sub(dir, 1, #prefix + 1) == prefix .. "/" then
            return true
        end
    end
    return false
end

local function source_of(dir, os_type, getenv)
    if os_type == "windows" then
        local normalized = normalize(dir, true)
        if string.find(normalized, "/scoop/", 1, true) then
            return "scoop"
        end
        for _, name in ipairs({ "ProgramFiles", "ProgramFiles(x86)" }) do
            local root = getenv(name)
            if root ~= nil and root ~= "" and starts_with_dir(normalized, normalize(root, true)) then
                return "system"
            end
        end
        return "path"
    end
    if is_homebrew(dir) then
        return "brew"
    end
    if string.sub(dir, 1, 10) == "/usr/local" then
        return "local"
    end
    if string.sub(dir, 1, 4) == "/usr" or dir == "/bin" or dir == "/sbin" then
        return "system"
    end
    if string.sub(dir, 1, 5) == "/opt/" then
        return "opt"
    end
    return "path"
end

-- Homebrew's prefix is `/opt/homebrew`, and EnvKeys appends `/bin`. Linking
-- that prefix would put every Homebrew binary on PATH. Use an opt keg only
-- when its lua reports the same version as the binary that was probed:
-- `opt/lua` can be 5.5 while `bin/lua` comes from `lua@5.4`.
local function sdk_root(dir, exists, probe, version, windows)
    local parent = string.match(dir, "^(.*)[/\\]bin$")
    if parent == nil or parent == "" then
        return dir
    end
    local binary_name = windows and "lua.exe" or "lua"
    local names = { "lua" }
    local short = string.match(version or "", "^(%d+%.%d+)")
    if short ~= nil then
        table.insert(names, "lua@" .. short)
    end
    for _, name in ipairs(names) do
        local keg = join(join(parent, "opt"), name)
        local binary = join(join(keg, "bin"), binary_name)
        if exists(binary) and probe(binary) == version then
            return keg
        end
    end
    return parent
end

function detect.parse_version(output)
    if type(output) ~= "string" or string.find(output, "LuaJIT", 1, true) then
        return nil
    end
    return string.match(output, "Lua (%d+%.%d+%.%d+)")
end

local function shell_quote(value)
    return "'" .. string.gsub(value, "'", "'\\''") .. "'"
end

function detect.probe_version(binary, os_type)
    if type(io.popen) ~= "function" then
        return nil
    end
    local command
    if os_type == "windows" then
        command = 'cmd /d /c "' .. string.gsub(binary, '"', "") .. '" -v 2>&1'
    else
        command = shell_quote(binary) .. " -v 2>&1"
    end
    local opened, handle = pcall(io.popen, command, "r")
    if not opened or handle == nil then
        return nil
    end
    local output = handle:read("*a") or ""
    handle:close()
    return detect.parse_version(output)
end

--- @param options table|nil os, getenv, exists and probe replace the host
--- @return table list of { version = name, path = sdk root, note = binary }
function detect.find_all(options)
    options = options or {}
    local os_type = options.os or RUNTIME.osType
    local getenv = options.getenv or os.getenv
    local exists = options.exists or function(path)
        local file = io.open(path, "rb")
        if file == nil then
            return false
        end
        file:close()
        return true
    end
    local probe = options.probe or function(binary)
        return detect.probe_version(binary, os_type)
    end
    local windows = os_type == "windows"
    local binary_name = windows and "lua.exe" or "lua"

    local found = {}
    local seen_dirs, seen_names, seen_roots = {}, {}, {}
    for _, candidate in ipairs(detect.candidate_dirs(os_type, getenv)) do
        local dir = string.gsub(candidate, "[/\\]+$", "")
        if dir == "" then
            dir = candidate
        end
        local key = normalize(dir, windows)
        if not seen_dirs[key] and not is_managed(dir, os_type, getenv) then
            seen_dirs[key] = true
            local binary = join(dir, binary_name)
            if exists(binary) then
                local version = probe(binary)
                if version ~= nil then
                    local name = version .. "-" .. source_of(dir, os_type, getenv)
                    local root = sdk_root(dir, exists, probe, version, windows)
                    local root_key = normalize(root, windows)
                    if not seen_names[name] and not seen_roots[root_key] then
                        seen_names[name] = true
                        seen_roots[root_key] = true
                        table.insert(found, { version = name, path = root, note = binary })
                    end
                end
            end
        end
    end
    return found
end

return detect
