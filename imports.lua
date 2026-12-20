local core = exports.valex_core
local resName = GetCurrentResourceName()

Valex = {}

function Valex.L(key, ...)
    local text = Locale and Locale[key]
    if (not text) then return key end
    if (select("#", ...) == 0) then return text end

    return text:format(...)
end

local function readLimit(limit)
    if (type(limit) ~= "table" or not limit[1] or not limit[2]) then return 10, 1000 end

    return limit[1], limit[2]
end

if (IsDuplicityVersion()) then

    local methods = {}

    local playerMeta = {

        __index = function(_, method)
            local fn = methods[method]
            if (fn) then return fn end

            fn = function(player, ...)
                return core:playerCall(player.source, method, ...)
            end

            methods[method] = fn

            return fn
        end,
    }

    function Valex.GetPlayer(plyId)
        local info = core:getPlayerInfo(plyId)
        if (not info) then return end

        return setmetatable({source = plyId, id = info.id, license = info.license, name = info.name}, playerMeta)
    end

    function Valex.GetPlayers()
        return core:getPlayers()
    end

    function Valex.GetPlayerByLicense(license)
        local plyId = core:getPlayerByLicense(license)

        return plyId and Valex.GetPlayer(plyId)
    end

    function Valex.Notify(plyId, text, kind, duration)
        TriggerClientEvent("valex_ui:Notify", plyId, {text = text, kind = kind or "info", duration = duration})
    end

    function Valex.OnNet(name, limit, handler)
        local count, perMs = readLimit(limit)

        RegisterNetEvent(name, function(...)
            local plyId = source
            if (not core:allowNet(plyId, name, count, perMs)) then return end

            handler(plyId, ...)
        end)
    end

    function Valex.RegisterCallback(name, handler, limit)
        local count, perMs = readLimit(limit)

        RegisterNetEvent("valex_cb:" .. name, function(clientRes, requestId, ...)
            if (type(clientRes) ~= "string" or #clientRes > 64 or math.type(requestId) ~= "integer") then return end

            local plyId = source
            if (not core:allowNet(plyId, name, count, perMs)) then return end

            TriggerClientEvent("valex_cbr:" .. clientRes, plyId, requestId, handler(plyId, ...))
        end)
    end

    function Valex.RegisterCommand(names, group, handler, info)
        local list = type(names) == "table" and names or {names}

        for i = 1, #list do
            local name = list[i]

            RegisterCommand(name, function(plyId, args, raw)
                local parsed = core:checkCommand(plyId, name, group, info, args)
                if (not parsed) then return end

                local specs = info and info.args or {}

                for j = 1, #specs do
                    local spec = specs[j]

                    if (spec.type == "player" and parsed[spec.name]) then parsed[spec.name] = Valex.GetPlayer(parsed[spec.name]) end
                end

                handler(plyId ~= 0 and Valex.GetPlayer(plyId) or nil, parsed, raw)
            end, false)
        end

        core:addSuggestion(list, group, info)
    end

    function Valex.SetSpawnResolver(resolver)
        core:setSpawnResolver(resolver)
    end

    local actions = {}

    function Valex.RegisterAction(def)
        actions[#actions + 1] = def

        return core:registerAction(def)
    end

    AddEventHandler("onResourceStart", function(resource)
        if (resource ~= "valex_core" or #actions == 0) then return end

        for i = 1, #actions do
            core:registerAction(actions[i])
        end
    end)

    return
end

local loaded = core:isLoaded()
local requestId = 0

local pending = {}

Valex.PlayerData = core:getPlayerData() or {}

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

AddEventHandler("onClientResourceStop", function(resource)
    if (resource == "valex_core") then loaded = false end
end)

RegisterNetEvent("valex_cbr:" .. resName, function(id, ...)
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

    TriggerServerEvent("valex_cb:" .. name, resName, id, ...)

    SetTimeout(10000, function()
        if (pending[id] ~= request) then return end

        pending[id] = nil

        request:resolve(false)
    end)

    local results = Citizen.Await(request)
    if (not results) then return end

    return table.unpack(results, 1, results.n)
end

local function isUiStarted()
    return GetResourceState("valex_ui") == "started"
end

function Valex.Notify(text, kind, duration)
    if (not isUiStarted()) then return end

    exports.valex_ui:notify({text = text, kind = kind or "info", duration = duration})
end

function Valex.OpenMenu(menu, onSelect, onClose)
    if (not isUiStarted()) then return end

    exports.valex_ui:openMenu(menu, onSelect, onClose)
end

function Valex.CloseMenu()
    if (not isUiStarted()) then return end

    exports.valex_ui:closeMenu()
end

function Valex.ShowPrompt(command, text)
    if (not isUiStarted()) then return end

    exports.valex_ui:showPrompt(command, text)
end

function Valex.HidePrompt()
    if (not isUiStarted()) then return end

    exports.valex_ui:hidePrompt()
end

function Valex.RegisterKey(command, text, defaultKey, onPress, onRelease)
    if (onRelease) then
        RegisterCommand("+" .. command, onPress, false)
        RegisterCommand("-" .. command, onRelease, false)
        RegisterKeyMapping("+" .. command, text, "keyboard", defaultKey)

        core:addKey("+" .. command, text)

        return
    end

    RegisterCommand(command, onPress, false)
    RegisterKeyMapping(command, text, "keyboard", defaultKey)

    core:addKey(command, text)
end