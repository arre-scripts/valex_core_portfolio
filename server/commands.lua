local suggestions = {}

local function replyError(plyId, text)
    if (plyId == 0) then
        print(text)

        return
    end

    Valex.Notify(plyId, text, "error")
end

local function getUsage(name, info, argName)
    local parts = {}
    local specs = info and info.args or {}

    for i = 1, #specs do
        local spec = specs[i]

        parts[#parts + 1] = spec.optional and ("[%s]"):format(spec.name) or ("<%s>"):format(spec.name)
    end

    return Valex.L("invalidArgument", argName, name, table.concat(parts, " "))
end

function CheckCommand(plyId, name, group, info, args)
    if (plyId ~= 0) then
        local player = Players[plyId]

        if (not player or not player:hasGroup(group)) then
            replyError(plyId, Valex.L("noPermission"))

            return
        end
    end

    local parsed = {}
    local specs = info and info.args
    if (not specs) then return parsed end

    for i = 1, #specs do
        local spec = specs[i]
        local value = args[i]

        if (spec.type == "rest") then
            value = args[i] and table.concat(args, " ", i) or nil
        end

        if (value == nil or value == "") then
            if (not spec.optional) then
                replyError(plyId, getUsage(name, info, spec.name))

                return
            end
        elseif (spec.type == "number") then
            local number = tonumber(value)

            if (not number) then
                replyError(plyId, getUsage(name, info, spec.name))

                return
            end

            parsed[spec.name] = number
        elseif (spec.type == "player") then
            local targetPlyId = math.tointeger(tonumber(value))

            if (not targetPlyId or not Players[targetPlyId]) then
                replyError(plyId, Valex.L("playerNotFound", value))

                return
            end

            parsed[spec.name] = targetPlyId
        else
            parsed[spec.name] = value
        end
    end

    return parsed
end

function AddCommandSuggestion(names, group, info, resource)
    if (type(names) == "string") then names = {names} end

    local params = info and info.rawParams or {}
    local specs = info and not info.rawParams and info.args or {}

    for i = 1, #specs do
        params[i] = {name = specs[i].name, help = specs[i].help}
    end

    for i = 1, #names do
        suggestions["/" .. names[i]] = {group = group, help = info and info.help or "", params = params, resource = resource}
    end

    for _, player in pairs(Players) do
        SendCommandSuggestions(player)
    end
end

function SendCommandSuggestions(player)
    local allowed = {}

    for name, suggestion in pairs(suggestions) do
        if (player:hasGroup(suggestion.group)) then
            allowed[#allowed + 1] = {name = name, help = suggestion.help, params = suggestion.params}
        else
            TriggerClientEvent("chat:removeSuggestion", player.source, name)
        end
    end

    TriggerClientEvent("chat:addSuggestions", player.source, allowed)
end

AddEventHandler("onResourceStop", function(resource)
    for name, suggestion in pairs(suggestions) do
        if (suggestion.resource == resource) then
            suggestions[name] = nil

            TriggerClientEvent("chat:removeSuggestion", -1, name)
        end
    end
end)

function Valex.RegisterCommand(names, group, handler, info)
    if (type(names) == "string") then names = {names} end

    for i = 1, #names do
        local name = names[i]

        RegisterCommand(name, function(plyId, args, raw)
            local parsed = CheckCommand(plyId, name, group, info, args)
            if (not parsed) then return end

            local specs = info and info.args or {}

            for j = 1, #specs do
                local spec = specs[j]

                if (spec.type == "player" and parsed[spec.name]) then parsed[spec.name] = Players[parsed[spec.name]] end
            end

            handler(Players[plyId], parsed, raw)
        end, false)
    end

    AddCommandSuggestion(names, group, info, "valex_core")
end

Valex.RegisterCallback("valex_core:GetCommands", function(plyId)
    local player = Players[plyId]
    local list = {}

    for name, suggestion in pairs(suggestions) do
        if (player:hasGroup(suggestion.group)) then
            list[#list + 1] = {name = name, help = suggestion.help, params = suggestion.params, group = suggestion.group}
        end
    end

    table.sort(list, function(a, b)
        return a.name < b.name
    end)

    return list
end, Config.RateLimits.commands)