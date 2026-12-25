local Version = {}

local function numeric_parts(version)
    local core = string.match(version, "^(%d+[%d%.]*)") or ""
    local nums = {}
    for part in string.gmatch(core, "%d+") do
        table.insert(nums, tonumber(part))
    end
    return nums
end

local function less(left, right)
    local left_parts = numeric_parts(left)
    local right_parts = numeric_parts(right)
    local count = math.max(#left_parts, #right_parts)
    for index = 1, count do
        local left_part = left_parts[index] or 0
        local right_part = right_parts[index] or 0
        if left_part ~= right_part then
            return left_part < right_part
        end
    end
    return false
end

local function is_release(version)
    return string.match(version, "^%d+%.%d+%.%d+$") ~= nil
end

-- Equal numeric versions keep the unsuffixed release. Remaining ties use a
-- stable name so map iteration order cannot change the result.
local function prefer_tie(current, candidate)
    local current_release = is_release(current)
    local candidate_release = is_release(candidate)
    if current_release ~= candidate_release then
        if candidate_release then
            return candidate
        end
        return current
    end
    if candidate < current then
        return candidate
    end
    return current
end

function Version.matches(installed, requested)
    if type(installed) ~= "string" or type(requested) ~= "string" or requested == "" then
        return false
    end
    if installed == requested then
        return true
    end
    if string.sub(installed, 1, #requested) ~= requested then
        return false
    end
    local boundary = string.sub(installed, #requested + 1, #requested + 1)
    return boundary == "." or boundary == "-"
end

function Version.best(versions, requested)
    if requested == nil or requested == "" or requested == "latest" then
        return nil
    end
    local chosen
    for _, version in ipairs(versions) do
        if Version.matches(version, requested) then
            if chosen == nil or less(chosen, version) then
                chosen = version
            elseif not less(version, chosen) then
                chosen = prefer_tie(chosen, version)
            end
        end
    end
    return chosen
end

return Version
