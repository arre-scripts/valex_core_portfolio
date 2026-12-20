local databaseReady = false

local joining = {}

CreateThread(function()
    Database.createTables()
    Usernames.createTables()

    databaseReady = true
end)

local function waitForDatabase()
    while (not databaseReady) do
        Wait(100)
    end
end

local function getBanMessage(seconds, reason)
    if (not seconds) then return Valex.L("bannedPermanent", reason) end

    return Valex.L("bannedUntil", os.date("!%Y-%m-%d %H:%M", seconds), reason)
end

local banKinds = {}

for i = 1, #Config.Bans.identifiers do
    banKinds[Config.Bans.identifiers[i]] = true
end

function GetBanValues(plyId, license)
    local values = {license}
    local identifiers = GetPlayerIdentifiers(plyId)

    for i = 1, #identifiers do
        local value = identifiers[i]
        local kind = value:match("^(%w+):")

        if (kind and banKinds[kind] and value ~= license) then values[#values + 1] = value end
    end

    if (not Config.Bans.tokens) then return values end

    local tokens = GetPlayerTokens(plyId)

    for i = 1, #tokens do
        values[#values + 1] = "token:" .. tokens[i]
    end

    return values
end

local function linkEvasion(ban, values, name)
    Database.addBanValues(ban.id, values)

    TriggerEvent("valex_core:BanEvasion", {banId = ban.id, bannedLicense = ban.license, license = values[1], name = name})
end

AddEventHandler("playerConnecting", function(name, setKickReason, deferrals)
    local plyId = source

    deferrals.defer()

    Wait(0)

    local license = GetPlayerIdentifierByType(plyId, "license")

    if (not license) then
        deferrals.done(Valex.L("noLicense"))

        return
    end

    deferrals.update(Valex.L("checkingBan"))

    waitForDatabase()

    local values = GetBanValues(plyId, license)
    local ban = Database.findBan(values)

    if (ban) then
        if (ban.license ~= license) then linkEvasion(ban, values, name) end

        deferrals.done(getBanMessage(ban.expires_at, ban.reason))

        return
    end

    local ghost = PlayersByLicense[license]
    if (ghost) then ghost:kick(Valex.L("alreadyConnected")) end

    Queue.enter(plyId, license, deferrals)
end)

RegisterNetEvent("valex_core:Join", function()
    local plyId = source
    if (Players[plyId] or joining[plyId]) then return end
    if (not IsWithinRateLimit(plyId, "valex_core:Join", Config.RateLimits.join[1], Config.RateLimits.join[2])) then return end

    joining[plyId] = true

    waitForDatabase()

    local license = GetPlayerIdentifierByType(plyId, "license")

    if (not license or PlayersByLicense[license]) then
        joining[plyId] = nil

        DropPlayer(tostring(plyId), Valex.L(license and "alreadyConnected" or "noLicense"))

        return
    end

    local name = (GetPlayerName(plyId) or ""):sub(1, 64)
    local dbRow = Database.loadPlayer(license, name)

    if (not joining[plyId]) then return end

    joining[plyId] = nil

    if (not dbRow) then
        DropPlayer(tostring(plyId), Valex.L("databaseError"))

        return
    end

    if (Naming.needsName(dbRow)) then return Naming.park(plyId, dbRow) end

    LoadPlayer(plyId, dbRow)
end)

function LoadPlayer(plyId, dbRow)
    local license = dbRow.license
    local player = ValexPlayer.new(dbRow, plyId)

    if (dbRow.fivem_name ~= player.fivemName) then Usernames.saveFivemName(player.id, player.fivemName) end
    if (Config.Admin.dutyOnJoin and player:hasGroup("support")) then player.duty = true end

    Players[plyId] = player
    PlayersByLicense[license] = player

    Database.saveIdentifiers(player.id, GetBanValues(plyId, license))

    ConfigureBucket(player.bucket)

    TriggerEvent("valex_core:PlayerLoaded", plyId)
    TriggerClientEvent("valex_core:Loaded", plyId, player:getClientData())
    TriggerClientEvent("valex_core:World", plyId, World)

    SendCommandSuggestions(player)

    player:spawn(ResolveSpawn(plyId, "join"), false)
end

AddEventHandler("playerDropped", function(reason)
    local plyId = source
    local player = Players[plyId]

    joining[plyId] = nil

    ClearRateLimits(plyId)

    if (not player) then return end

    TriggerEvent("valex_core:PlayerDropped", plyId, reason)

    Database.savePlayer(player)
    Queue.left(player.license)

    player.respawnToken += 1
    Players[plyId] = nil
    PlayersByLicense[player.license] = nil
end)

AddEventHandler("onResourceStop", function(resource)
    if (resource ~= "valex_core") then return end

    Database.saveChanged(true)
end)