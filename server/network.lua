local rateWindows = {}

function IsWithinRateLimit(plyId, name, count, perMs)
    local byPlayer = rateWindows[name]

    if (not byPlayer) then
        byPlayer = {}
        rateWindows[name] = byPlayer
    end

    local now = GetGameTimer()
    local window = byPlayer[plyId]

    if (not window) then
        byPlayer[plyId] = {now, 1}

        return true
    end

    if (now - window[1] >= perMs) then
        window[1] = now
        window[2] = 1

        return true
    end

    if (window[2] >= count) then
        local player = Players[plyId]
        if (player) then GuardSpam(player) end

        return false
    end

    window[2] += 1

    return true
end

function ClearRateLimits(plyId)
    for _, byPlayer in pairs(rateWindows) do
        byPlayer[plyId] = nil
    end
end

function ReadLimit(limit)
    local default = Config.RateLimits.default
    if (type(limit) ~= "table") then return default[1], default[2] end

    local count = math.tointeger(limit[1])
    local perMs = math.tointeger(limit[2])
    if (not count or not perMs or count < 1 or perMs < 1) then return default[1], default[2] end

    return count, perMs
end

function Valex.OnNet(name, limit, handler)
    local count, perMs = ReadLimit(limit)

    RegisterNetEvent(name, function(...)
        local plyId = source
        if (not Players[plyId]) then return end
        if (not IsWithinRateLimit(plyId, name, count, perMs)) then return end

        handler(plyId, ...)
    end)
end

function Valex.RegisterCallback(name, handler, limit)
    local count, perMs = ReadLimit(limit)

    RegisterNetEvent("valex_cb:" .. name, function(resName, requestId, ...)
        local plyId = source
        if (not Players[plyId]) then return end
        if (type(resName) ~= "string" or #resName > 64 or math.type(requestId) ~= "integer") then return end
        if (not IsWithinRateLimit(plyId, name, count, perMs)) then return end

        TriggerClientEvent("valex_cbr:" .. resName, plyId, requestId, handler(plyId, ...))
    end)
end