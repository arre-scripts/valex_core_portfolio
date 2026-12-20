local loaded = false
local requestId = 0

local pending = {}

Valex.PlayerData = {}

RegisterNetEvent("valex_core:Loaded", function(playerData)
    local data = Valex.PlayerData

    for key in pairs(data) do
        data[key] = nil
    end

    for key, value in pairs(playerData) do
        data[key] = value
    end

    loaded = true
end)

RegisterNetEvent("valex_core:DataChanged", function(key, value)
    Valex.PlayerData[key] = value
end)

RegisterNetEvent("valex_cbr:valex_core", function(id, ...)
    local request = pending[id]
    if (not request) then return end

    pending[id] = nil

    request:resolve(table.pack(...))
end)

function Valex.IsLoaded()
    return loaded
end

function Valex.Await(name, ...)
    requestId += 1

    local id = requestId
    local request = promise.new()

    pending[id] = request

    TriggerServerEvent("valex_cb:" .. name, "valex_core", id, ...)

    SetTimeout(10000, function()
        if (pending[id] ~= request) then return end

        pending[id] = nil

        request:resolve(false)
    end)

    local results = Citizen.Await(request)
    if (not results) then return end

    return table.unpack(results, 1, results.n)
end

function Valex.Notify(text, kind, duration)
    if (GetResourceState("valex_ui") ~= "started") then return end

    exports.valex_ui:notify({text = text, kind = kind or "info", duration = duration})
end

exports("getPlayerData", function()
    return Valex.PlayerData
end)

exports("isLoaded", function()
    return loaded
end)

CreateThread(function()
    while (not NetworkIsSessionStarted()) do
        Wait(250)
    end

    ApplyWorldRules()

    TriggerServerEvent("valex_core:Join")
end)