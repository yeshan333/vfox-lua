local http = require("http")
local json = require("json")
local has_archiver, archiver = pcall(require, "vfox.archiver")
local Files = require("files")
local Utils = require("utils")

local luarocks = {}
-- Keep the fallback compatible with every Lua version in the E2E matrix.
local fallback_version = "3.13.0"
local archive_name = "luarocks.tar.gz"
local archive_sha256 = {
    -- GitHub tag v3.13.0, commit 3421bedc2ce2b64e79530bb97497531b014899a8.
    ["3.13.0"] = "71adfead6966e2912034b8fb8103dd343c3adc6c91a276f1d209eebbaefe3a15",
}
local default_api = "https://api.github.com"
local default_web = "https://github.com"

local function trim_slash(url)
    return (string.gsub(url, "/+$", ""))
end

-- Read inside the call. Older vfox builds omit these fields, and a value
-- captured at require time would miss a mirror configured later.
function luarocks.github_roots()
    local api, web = default_api, default_web
    local runtime = rawget(_G, "RUNTIME")
    if type(runtime) == "table" then
        if type(runtime.githubApiBaseUrl) == "string" and runtime.githubApiBaseUrl ~= "" then
            api = trim_slash(runtime.githubApiBaseUrl)
        end
        if type(runtime.githubBaseUrl) == "string" and runtime.githubBaseUrl ~= "" then
            web = trim_slash(runtime.githubBaseUrl)
        end
    end
    return api, web
end

function luarocks.release_url()
    local api = luarocks.github_roots()
    return api .. "/repos/luarocks/luarocks/releases/latest"
end

function luarocks.archive_url(version)
    local _, web = luarocks.github_roots()
    return web .. "/luarocks/luarocks/archive/refs/tags/v" .. version .. ".tar.gz"
end

local function pinned_sha256(version)
    local digest = archive_sha256[version]
    if type(digest) == "string" and #digest == 64 and digest:match("^%x+$") then
        return digest
    end
end

local function release_version()
    local resp, err = (http.try_get or http.get)({
        url = luarocks.release_url(),
    })
    if err == nil and resp and resp.status_code == 200 then
        local decoded, data = pcall(json.decode, resp.body)
        if decoded and type(data) == "table" and type(data.tag_name) == "string" then
            local version = string.match(data.tag_name, "^v(%d+%.%d+%.%d+)$")
            if version and pinned_sha256(version) then
                return version
            elseif version then
                print("Warning: no pinned SHA-256 for LuaRocks " .. version .. "; using " .. fallback_version .. ".")
                return fallback_version
            end
        end
    end
    print("Warning: could not resolve the latest LuaRocks release; using " .. fallback_version .. ".")
    return fallback_version
end

local function cleanup(path)
    local removed, err = pcall(Files.remove, path)
    if not removed then
        print("Warning: could not clean up " .. path .. ": " .. tostring(err))
    end
end

function luarocks.install(path)
    local version = release_version()
    local digest = pinned_sha256(version)
    if not digest then
        print("Warning: LuaRocks installation skipped: no pinned SHA-256 for " .. version .. ".")
        return
    end
    local archive = path .. "/" .. archive_name
    local source = path .. "/luarocks-source"
    local prefix = path .. "/luarocks"
    local extract_started, bootstrap_started = false, false
    local quote = Files.shell_quote
    local request = {
        url = luarocks.archive_url(version),
    }
    local download_err
    if http.try_download_file then
        local downloaded, err = http.try_download_file(request, archive)
        if not downloaded then
            download_err = err or "LuaRocks download failed"
        end
    else
        download_err = http.download_file(request, archive)
    end
    local ok, err = false, download_err
    if download_err == nil then
        ok, err = pcall(function()
            local verifier
            if Utils.is_success_status(os.execute("command -v sha256sum >/dev/null 2>&1")) then
                verifier = "sha256sum -c -"
            elseif Utils.is_success_status(os.execute("command -v shasum >/dev/null 2>&1")) then
                verifier = "shasum -a 256 -c -"
            else
                error("LuaRocks SHA-256 verification requires sha256sum or shasum")
            end
            -- Keep the install path out of the checksum file format. Only the fixed basename is checked.
            local check = "cd " .. quote(path) .. " && printf '%s\\n' " ..
                quote(digest .. "  " .. archive_name) .. " | " .. verifier
            assert(Utils.is_success_status(os.execute(check)), "SHA-256 verification failed for LuaRocks " .. version)

            extract_started = true
            if has_archiver then
                local extract_err = archiver.decompress(archive, source)
                assert(extract_err == nil, extract_err)
            else
                -- mise's async archiver also cannot yield inside pcall. Use a quoted
                -- tar command here so optional extraction failures still preserve Lua.
                local command = "mkdir -p " .. quote(source) .. " && tar xzf " .. quote(archive) ..
                    " -C " .. quote(source) .. " --strip-components=1"
                assert(Utils.is_success_status(os.execute(command)), "LuaRocks extraction failed")
            end
            assert(Files.exists(source .. "/configure"), "LuaRocks configure script not found")
            local configure = "cd " .. quote(source) .. " && ./configure" ..
                " --with-lua=" .. quote(path) ..
                " --with-lua-include=" .. quote(path .. "/include") ..
                " --with-lua-lib=" .. quote(path .. "/lib") ..
                " --prefix=" .. quote(prefix)
            assert(Utils.is_success_status(os.execute(configure)), "LuaRocks configure failed")
            bootstrap_started = true
            assert(Utils.is_success_status(os.execute("cd " .. quote(source) .. " && make bootstrap")),
                "LuaRocks bootstrap failed")
        end)
    end

    -- LuaRocks is optional: leave a working Lua installation on failure.
    if not ok then
        print("Warning: LuaRocks installation skipped: " .. tostring(err))
    end
    if Files.exists(archive) then
        cleanup(archive)
    end
    if extract_started then
        cleanup(source)
    end
    if not ok and bootstrap_started then
        cleanup(prefix)
    end
end

return luarocks
