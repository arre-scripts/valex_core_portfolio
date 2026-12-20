local argTypes = {number = true, integer = true, string = true, text = true, duration = true, choice = true}
local targetKinds = {player = true, self = true, account = true}

local defaultStringLength = 64
local defaultTextLength = 255

local durationUnits = {m = 60, h = 3600, d = 86400, w = 604800}

Actions = {

    byId = {},

    byCommand = {},
}

local registeredCommands = {}

function ParseDuration(text)
    if (text == "0" or text == "perm") then return 0 end

    local amount, unit = text:match("^(%d+)([mhdw])$")
    if (not amount) then return end

    local seconds = tonumber(amount) * durationUnits[unit]
    if (seconds <= 0 or seconds > 315360000) then return end

    return seconds
end

function NormaliseLicense(value)
    if (type(value) ~= "string") then return end
    if (value:sub(1, 8) == "license:") then value = value:sub(9) end
    if (not value:match("^%x+$") or #value < 32 or #value > 64) then return end

    return "license:" .. value:lower()
end

local function getGroup(def)
    if (def.locked) then return def.group end

    local saved = GetResourceKvpString("group:" .. def.id)
    saved = saved and Config.Groups.renamed[saved] or saved
    if (saved and GroupRank[saved]) then return saved end

    return def.group
end

local function parseArg(spec, value)
    local kind = spec.type

    if (kind == "number" or kind == "integer") then
        local number = tonumber(value)
        if (not number or number ~= number) then return end
        if (kind == "integer") then number = math.tointeger(number) end
        if (not number) then return end
        if (spec.min and number < spec.min) then return end
        if (spec.max and number > spec.max) then return end

        return number
    end

    if (type(value) == "number") then value = tostring(value) end
    if (type(value) ~= "string") then return end

    value = value:gsub("%c", ""):match("^%s*(.-)%s*$")
    if (value == "") then return end

    if (kind == "duration") then return ParseDuration(value) and value or nil end

    if (kind == "choice") then
        for i = 1, #spec.options do
            if (spec.options[i] == value) then return value end
        end

        return
    end

    local maxLength = spec.max or (kind == "text" and defaultTextLength or defaultStringLength)
    if (#value > maxLength) then return end

    return value
end

local function getRank(plyId)
    local player = Players[plyId]

    return player and GroupRank[player:getGroup()] or 1
end

function GetLicenseRank(license, savedGroup)
    local player = PlayersByLicense[license]
    if (player) then return GroupRank[player:getGroup()] end

    local order = Config.Groups.order
    local rank = GroupRank[savedGroup] or 1

    for i = #order, rank + 1, -1 do
        if (IsPrincipalAceAllowed("identifier." .. license, "valex.group." .. order[i])) then return i end
    end

    return rank
end

local function resolveTarget(def, actorId, value)
    if (value == nil or value == "") then
        if (def.target ~= "self") then return nil, "actionNeedsTarget" end
        if (actorId == 0) then return nil, "consoleOnlyPlayer" end

        value = actorId
    end

    local targetPlyId = math.tointeger(tonumber(value))
    local license = not targetPlyId and def.target == "account" and NormaliseLicense(value)

    if (targetPlyId) then
        local player = Players[targetPlyId]
        if (not player) then return nil, "playerNotFound", tostring(value) end

        return {id = targetPlyId, license = player.license, name = player.name, rank = getRank(targetPlyId)}
    end

    if (not license) then return nil, "playerNotFound", tostring(value) end

    local online = PlayersByLicense[license]
    if (online) then return {id = online.source, license = license, name = online.name, rank = getRank(online.source)} end

    local account = Database.getAccountBrief(license)
    if (not account) then return nil, "accountNotFound", license end

    return {license = license, name = account.name, rank = GetLicenseRank(license, account.group_name)}
end

local function parseArgs(def, rawArgs)
    local args = {}
    local specs = def.args or {}

    for i = 1, #specs do
        local spec = specs[i]
        local raw = rawArgs[spec.name]

        if (raw == nil or raw == "") then
            if (not spec.optional) then return nil, spec.name end
        else
            local value = parseArg(spec, raw)
            if (value == nil) then return nil, spec.name end

            args[spec.name] = value
        end
    end

    return args
end

local function getUsage(def)
    local parts = {}

    if (def.target) then parts[1] = def.target == "self" and "[id]" or (def.target == "account" and "<id|license>" or "<id>") end

    local specs = def.args or {}

    for i = 1, #specs do
        local spec = specs[i]

        parts[#parts + 1] = spec.optional and ("[%s]"):format(spec.name) or ("<%s>"):format(spec.name)
    end

    return table.concat(parts, " ")
end

local function logAction(record)
    TriggerEvent("valex_core:ActionLogged", record)
end

local function finish(actorId, def, target, args, via, result)
    local actor = Players[actorId]

    logAction({
        action = def.id,
        ok = result.ok,
        message = result.message,
        via = via,
        actorId = actorId,
        actorLicense = actor and actor.license or "console",
        actorName = actor and actor.name or "console",
        targetId = target and target.id,
        targetLicense = target and target.license,
        targetName = target and target.name,
        args = args,
        at = os.time(),
    })
end

local function refuse(key, ...)
    return {ok = false, message = Valex.L(key, ...)}
end

function RunAction(actorId, id, targetValue, rawArgs, via)
    local def = type(id) == "string" and Actions.byId[id]
    if (not def or def.view) then return refuse("actionUnknown") end

    local actor = Players[actorId]
    if (actorId ~= 0 and not actor) then return refuse("actionUnknown") end
    if (actorId == 0 and def.console == false) then return refuse("consoleOnlyPlayer") end

    if (actor) then
        local limit = def.limit or Config.RateLimits.action
        if (not IsWithinRateLimit(actorId, "action:" .. def.id, limit[1], limit[2])) then return refuse("actionTooFast") end

        if (not actor:hasGroup(getGroup(def))) then
            local result = refuse("noPermission")

            finish(actorId, def, nil, nil, via, result)

            return result
        end

        if (def.duty ~= false and not actor.duty) then return refuse("actionOffDuty") end
    end

    local target, errorKey, errorArg = nil, nil, nil

    if (def.target) then
        target, errorKey, errorArg = resolveTarget(def, actorId, targetValue)
        if (not target) then return refuse(errorKey or "actionFailed", errorArg) end
    end

    if (actor and target and target.license ~= actor.license and target.rank >= getRank(actorId)) then
        local result = refuse("actionRank", target.name)

        finish(actorId, def, target, nil, via, result)

        return result
    end

    local args, badArg = parseArgs(def, type(rawArgs) == "table" and rawArgs or {})
    if (not args) then return refuse("invalidArgument", badArg, def.command and def.command[1] or def.id, getUsage(def)) end

    local ctx = {
        actorId = actorId,
        actorLicense = actor and actor.license or "console",
        actorName = actor and actor.name or "console",
        targetId = target and target.id,
        targetLicense = target and target.license,
        targetName = target and target.name,
        args = args,
        via = via,
    }

    local success, ok, message, data = pcall(def.handler, ctx)

    if (not success) then
        print(("^1[valex_core] action %s failed: %s^0"):format(def.id, tostring(ok)))

        ok, message, data = false, Valex.L("actionFailed"), nil
    end

    local result = {ok = ok == true, message = type(message) == "string" and message or nil, data = data}

    finish(actorId, def, target, args, via, result)

    return result
end

local function hasOption(spec, word)
    for i = 1, #spec.options do
        if (spec.options[i] == word) then return true end
    end

    return false
end

local function readWords(def, words)
    local index = 1
    local targetValue = nil

    if (def.target) then
        targetValue = words[1]
        index = 2
    end

    local rawArgs = {}
    local specs = def.args or {}

    for i = 1, #specs do
        local spec = specs[i]

        if (spec.type == "text") then
            rawArgs[spec.name] = words[index] and table.concat(words, " ", index) or nil

            break
        end

        local word = words[index]

        if (not (spec.type == "choice" and spec.optional and word and not hasOption(spec, word))) then
            rawArgs[spec.name] = word
            index += 1
        end
    end

    return targetValue, rawArgs
end

local function registerChatCommand(name)
    if (registeredCommands[name]) then return end

    registeredCommands[name] = true

    RegisterCommand(name, function(plyId, words)
        local def = Actions.byId[Actions.byCommand[name] or ""]
        if (not def) then return end

        local targetValue, rawArgs = readWords(def, words)
        local result = RunAction(plyId, def.id, targetValue, rawArgs, "command")
        if (not result.message) then return end

        if (plyId == 0) then return print(result.message) end

        Valex.Notify(plyId, result.message, result.ok and "success" or "error")
    end, false)
end

local function addSuggestions(def)
    if (not def.command) then return end

    local params = {}

    if (def.target) then params[1] = {name = def.target == "account" and "id|license" or "id", help = Valex.L("argTarget")} end

    local specs = def.args or {}

    for i = 1, #specs do
        params[#params + 1] = {name = specs[i].name, help = specs[i].label}
    end

    AddCommandSuggestion(def.command, getGroup(def), {help = def.help or def.label, rawParams = params}, def.resource)
end

local function validate(payload)
    if (type(payload) ~= "table") then return "not a table" end
    if (type(payload.id) ~= "string" or not payload.id:match("^[%w_%.]+$")) then return "id" end
    if (not GroupRank[payload.group]) then return "group" end
    if (type(payload.label) ~= "string") then return "label" end
    if (payload.target ~= nil and not targetKinds[payload.target]) then return "target" end
    if (not payload.view and type(payload.handler) ~= "function" and type(payload.handler) ~= "table") then return "handler" end

    local specs = payload.args or {}
    if (type(specs) ~= "table") then return "args" end

    for i = 1, #specs do
        local spec = specs[i]
        if (type(spec) ~= "table" or type(spec.name) ~= "string" or not argTypes[spec.type]) then return "args " .. i end
        if (spec.type == "choice" and type(spec.options) ~= "table") then return "options of " .. spec.name end
    end
end

function RegisterAction(payload, resource)
    local problem = validate(payload)

    if (problem) then
        print(("^3[valex_core] action %s of %s is left out: %s^0"):format(tostring(payload and payload.id), resource, problem))

        return false
    end

    local def = payload

    def.resource = resource

    if (type(def.command) == "string") then def.command = {def.command} end

    Actions.byId[def.id] = def

    local names = def.command or {}

    for i = 1, #names do
        Actions.byCommand[names[i]] = def.id

        registerChatCommand(names[i])
    end

    addSuggestions(def)

    TriggerEvent("valex_core:ActionsChanged")

    return true
end

local function getMeta(def)
    return {
        id = def.id,
        label = def.label,
        help = def.help,
        category = def.category,
        command = def.command and def.command[1],
        target = def.target,
        args = def.args,
        confirm = def.confirm == true,
        view = def.view == true,
        locked = def.locked == true,
        duty = def.duty ~= false,
        group = getGroup(def),
        defaultGroup = def.group,
        resource = def.resource,
    }
end

function ListActions(plyId)
    local player = plyId and Players[plyId]
    local list = {}

    for _, def in pairs(Actions.byId) do
        if (not plyId or (player and player:hasGroup(getGroup(def)))) then list[#list + 1] = getMeta(def) end
    end

    return list
end

function CanUseAction(plyId, id)
    local def = Actions.byId[id]
    local player = Players[plyId]
    if (not def or not player) then return false end
    if (def.duty ~= false and not player.duty) then return false end

    return player:hasGroup(getGroup(def))
end

function SetActionGroup(id, group)
    local def = Actions.byId[id]
    if (not def or def.locked) then return false end
    if (group ~= nil and not GroupRank[group]) then return false end

    if (group == nil or group == def.group) then
        DeleteResourceKvp("group:" .. id)
    else
        SetResourceKvp("group:" .. id, group)
    end

    addSuggestions(def)

    TriggerEvent("valex_core:ActionsChanged")

    return true
end

AddEventHandler("onResourceStop", function(resource)
    local removed = false

    for id, def in pairs(Actions.byId) do
        if (def.resource == resource) then
            Actions.byId[id] = nil
            removed = true
        end
    end

    if (removed) then TriggerEvent("valex_core:ActionsChanged") end
end)

function Valex.RegisterAction(def)
    RegisterAction(def, "valex_core")
end