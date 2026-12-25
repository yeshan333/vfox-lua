local Files = require("files")

local function runtime_path(installDir)
    local bin = installDir .. "/bin"
    local name = RUNTIME.osType == "windows" and "lua.exe" or "lua"
    if Files.exists(bin .. "/" .. name) then
        return bin
    end
    if Files.exists(installDir .. "/" .. name) then
        return installDir
    end
    -- A source install that has not finished, and the plugin tests, still
    -- expose bin so activation does not depend on a file existing yet.
    return bin
end

function PLUGIN:EnvKeys(ctx)
    local installDir = string.gsub(ctx.path, "\\", "/")
    local shortVersion = string.match(ctx.sdkInfo.lua.version, "^(%d+%.%d+)")
    local envs = {
        { key = "PATH", value = runtime_path(installDir) },
    }

    local luarocksBin = installDir .. "/luarocks/bin"
    if not Files.exists(luarocksBin .. "/luarocks") then
        return envs
    end
    table.insert(envs, { key = "PATH", value = luarocksBin })

    if shortVersion then
        local paths, cpaths = {}, {}
        for _, prefix in ipairs({ installDir, installDir .. "/luarocks" }) do
            local share = prefix .. "/share/lua/" .. shortVersion
            table.insert(paths, share .. "/?.lua")
            table.insert(paths, share .. "/?/init.lua")
            table.insert(cpaths, prefix .. "/lib/lua/" .. shortVersion .. "/?.so")
        end
        table.insert(envs, {
            key = "LUA_INIT",
            value = "package.path = package.path .. " .. string.format("%q", ";" .. table.concat(paths, ";")) ..
                "\npackage.cpath = package.cpath .. " .. string.format("%q", ";" .. table.concat(cpaths, ";")),
        })
    end
    return envs
end
