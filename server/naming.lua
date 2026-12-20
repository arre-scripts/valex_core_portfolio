Naming = {}

local settings = Config.Usernames

local parked = {}

local renaming = {}

function Naming.needsName(dbRow)
    return dbRow.username_key == nil or dbRow.name_reset == true or dbRow.name_reset == 1
end

local function accountOfRow(dbRow)
    return {id = dbRow.id, license = dbRow.license, name = dbRow.name, hasName = dbRow.username_key ~= nil}
end

local function accountOfPlayer(player)
    return {id = player.id, license = player.license, name = player.name, hasName = true}
end

local function accountOf(plyId)
    local entry = parked[plyId]
    if (entry) then return accountOfRow(entry.dbRow) end

    local player = Players[plyId]
    if (player and renaming[plyId]) then return accountOfPlayer(player) end

    return nil
end

local function suggestionFor(plyId, account)
    local fivemName = GetPlayerName(plyId)

    if (account.hasName or Usernames.problem(fivemName)) then return nil end
    if (Usernames.holder(Usernames.key(fivemName))) then return nil end

    return fivemName
end

local function sendAsk(plyId)
    local account = accountOf(plyId)
    if (not account) then return end

    TriggerClientEvent("valex_core:AskName", plyId, {
        reason = account.hasName and "staff" or "first",
        isLoaded = Players[plyId] ~= nil,
        current = account.hasName and account.name or nil,
        suggestion = suggestionFor(plyId, account),
        min = settings.min,
        max = settings.max,
    })
end

local function askInLobby(player)
    if (player.bucket ~= 0 or player.combat or player.state ~= "alive") then return false end

    sendAsk(player.source)

    return true
end

function Naming.park(plyId, dbRow)

    for otherId, entry in pairs(parked) do
        if (otherId ~= plyId and entry.dbRow.license == dbRow.license) then
            parked[otherId] = nil

            DropPlayer(tostring(otherId), Valex.L("alreadyConnected"))
        end
    end

    parked[plyId] = {dbRow = dbRow, isBusy = false}

    ConfigureBucket(settings.bucket)
    SetPlayerRoutingBucket(plyId, settings.bucket)

    sendAsk(plyId)
end

local function applyName(account, name, byName)
    local oldName = account.name
    local player = PlayersByLicense[account.license]
    local plyId = player and player.source

    if (player) then
        player.name = name
        renaming[plyId] = nil

        player:sync("name", name)
        TriggerClientEvent("valex_core:NameSet", plyId, name)
    end

    TriggerEvent("valex_core:NameChanged", plyId, name, {id = account.id, license = account.license, oldName = oldName, byName = byName})

    for parkedId, entry in pairs(parked) do
        local dbRow = entry.dbRow

        if (dbRow.license == account.license) then
            parked[parkedId] = nil
            dbRow.name = name
            dbRow.username_key = Usernames.key(name)
            dbRow.name_reset = false

            TriggerClientEvent("valex_core:NameSet", parkedId, name)
            SetPlayerRoutingBucket(parkedId, 0)

            LoadPlayer(parkedId, dbRow)
        end
    end
end

function Naming.give(account, raw, byName)
    local check = Usernames.check(account, raw)
    if (check.status ~= "free") then return check end

    if (not Usernames.claim(account, raw, byName)) then
        return {status = "taken", text = Valex.L("nameTaken", raw), suggestions = Usernames.suggest(raw)}
    end

    applyName(account, raw, byName)

    return {status = "done", text = raw}
end

function Naming.requireNew(account)
    Usernames.requireNew(account.id)

    local player = PlayersByLicense[account.license]

    if (player) then
        renaming[player.source] = true

        return askInLobby(player) and "now" or "later"
    end

    return "joining"
end

function Naming.isAsked(plyId)
    return parked[plyId] ~= nil or renaming[plyId] == true
end

RegisterNetEvent("valex_core:CheckName", function(requestId, raw)
    local plyId = source

    if (math.type(requestId) ~= "integer") then return end
    if (not Naming.isAsked(plyId)) then return end
    if (not IsWithinRateLimit(plyId, "valex_core:CheckName", settings.checkLimit[1], settings.checkLimit[2])) then return end

    local account = accountOf(plyId)
    if (not account) then return end

    local check = Usernames.check(account, raw)

    TriggerClientEvent("valex_core:NameAnswer", plyId, requestId, check)
end)

RegisterNetEvent("valex_core:ChooseName", function(requestId, raw)
    local plyId = source

    if (math.type(requestId) ~= "integer") then return end
    if (not IsWithinRateLimit(plyId, "valex_core:ChooseName", settings.chooseLimit[1], settings.chooseLimit[2])) then return end

    if (not Naming.isAsked(plyId)) then
        local player = Players[plyId]
        if (player) then TriggerClientEvent("valex_core:NameAnswer", plyId, requestId, {status = "done", text = player.name}) end

        return
    end

    local account = accountOf(plyId)
    if (not account) then return end

    local entry = parked[plyId]
    if (entry and entry.isBusy) then return end

    if (entry) then entry.isBusy = true end

    local result = Naming.give(account, raw, "")

    if (entry and parked[plyId] == entry) then entry.isBusy = false end

    TriggerClientEvent("valex_core:NameAnswer", plyId, requestId, result)
end)

RegisterNetEvent("valex_core:NameReady", function()
    local plyId = source
    if (not IsWithinRateLimit(plyId, "valex_core:NameReady", 3, 5000)) then return end

    if (parked[plyId]) then return sendAsk(plyId) end

    local player = Players[plyId]
    if (player and renaming[plyId]) then askInLobby(player) end
end)

AddEventHandler("valex_core:BucketChanged", function(plyId, bucket)
    if (not renaming[plyId] or bucket ~= 0) then return end

    askInLobby(Players[plyId])
end)

AddEventHandler("valex_core:PlayerSpawned", function(plyId)
    if (not renaming[plyId]) then return end

    askInLobby(Players[plyId])
end)

AddEventHandler("playerDropped", function()
    parked[source] = nil
    renaming[source] = nil
end)

local function onChatMessage(plyId, message, hookRef)
    if (plyId < 1) then return end

    local player = Players[plyId]
    if (not player) then return hookRef.cancel() end
    if (type(message.args) ~= "table" or #message.args < 2) then return end

    hookRef.updateMessage({args = {player.name, message.args[#message.args]}})

    local tag = Config.Groups.tags[player:getGroup()]
    if (tag and hookRef.addTag) then hookRef.addTag(tag.label, tag.color, 10) end
end

local function hookChat()
    if (GetResourceState("valex_chat") ~= "started") then return end

    exports.valex_chat:registerMessageHook(onChatMessage)
end

AddEventHandler("onResourceStart", function(resource)
    if (resource == "valex_chat") then hookChat() end
end)

hookChat()

local function changeWait(dbId)
    local last = MySQL.scalar.await("SELECT UNIX_TIMESTAMP(MAX(created_at)) FROM player_names WHERE player_id = ? AND by_name = ''", {dbId})
    if (type(last) ~= "number") then return 0 end

    return math.max(0, math.floor(last + settings.changeDays * 86400 - os.time()))
end

local renamingSelf = {}

Valex.RegisterCallback("valex_core:GetRename", function(plyId)
    local player = Players[plyId]
    if (not player) then return nil end

    return {name = player.name, wait = changeWait(player.id), days = settings.changeDays, min = settings.min, max = settings.max}
end)

Valex.RegisterCallback("valex_core:CheckRename", function(plyId, raw)
    local player = Players[plyId]
    if (not player) then return {status = "invalid"} end

    return Usernames.check(accountOfPlayer(player), raw)
end, settings.checkLimit)

Valex.RegisterCallback("valex_core:Rename", function(plyId, raw)
    local player = Players[plyId]
    if (not player) then return {status = "invalid"} end

    if (renamingSelf[plyId]) then return {status = "invalid"} end

    renamingSelf[plyId] = true

    local wait = changeWait(player.id)
    local result

    if (wait > 0) then
        result = {status = "invalid", text = Valex.L("nameChangeWait", math.ceil(wait / 86400))}
    else
        result = Naming.give(accountOfPlayer(player), raw, "")
    end

    renamingSelf[plyId] = nil

    return result
end, settings.chooseLimit)

AddEventHandler("playerDropped", function()
    renamingSelf[source] = nil
end)
