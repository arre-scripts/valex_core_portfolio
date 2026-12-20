exports("isLoaded", function(plyId)
    return Players[plyId] ~= nil
end)

exports("getPlayerInfo", function(plyId)
    local player = Players[plyId]
    if (not player) then return end

    return {id = player.id, license = player.license, name = player.name}
end)

exports("getPlayerByLicense", function(license)
    local player = Valex.GetPlayerByLicense(license)

    return player and player.source
end)

exports("getPlayers", Valex.GetPlayers)

exports("playerCall", function(plyId, method, ...)
    local player = Players[plyId]
    if (not player or not PublicMethods[method]) then return end

    return player[method](player, ...)
end)

exports("allowNet", function(plyId, name, count, perMs)
    if (not Players[plyId]) then return false end

    return IsWithinRateLimit(plyId, name, count, perMs)
end)

exports("checkCommand", CheckCommand)

exports("addSuggestion", function(names, group, info)
    AddCommandSuggestion(names, group, info, GetInvokingResource() or "valex_core")
end)

exports("setSpawnResolver", function(resolver)
    SetSpawnResolver(resolver, GetInvokingResource())
end)

exports("registerAction", function(def)
    return RegisterAction(def, GetInvokingResource() or "valex_core")
end)

exports("runAction", function(plyId, id, target, args, via)
    return RunAction(plyId, id, target, type(args) == "table" and args or {}, via == "anticheat" and "anticheat" or "menu")
end)

local function getState(plyId, player)
    return {
        id = plyId,
        name = player.name,
        fivemName = player.fivemName,
        license = player.license,
        group = player:getGroup(),
        money = player.money,
        bucket = player.bucket,
        state = player.state,
        combat = player.combat,
        duty = player.duty,
        hidden = player.hidden,
        exempt = player.gExempt,
        frozen = player.frozen,
        kills = player.sessionKills,
        deaths = player.sessionDeaths,
        assists = player.sessionAssists,
        damage = player.sessionDamage,
        headshots = player.sessionHeadshots,
        joined = player.sessionStart,
    }
end

exports("getPlayerList", function()
    local list = {}

    for plyId, player in pairs(Players) do
        list[#list + 1] = getState(plyId, player)
    end

    return list
end)

exports("getPlayerState", function(plyId)
    local player = Players[plyId]

    return player and getState(plyId, player)
end)

exports("listActions", ListActions)
exports("canUseAction", CanUseAction)
exports("setActionGroup", SetActionGroup)
exports("getGuardStats", GetGuardStats)
exports("parseDuration", ParseDuration)

exports("setGunStats", SetGunStats)

exports("getAccount", function(license)
    license = NormaliseLicense(license)
    if (not license) then return end

    local account = Database.getAccount(license)

    if (account) then account.pastNames = Usernames.history(account.id) end

    return account
end)

exports("findAccounts", function(text)
    if (type(text) ~= "string" or #text < 2 or #text > 64) then return {} end

    return Database.findAccounts(text)
end)

exports("getStaffAccounts", Database.getStaffAccounts)

exports("getBans", function(filter)
    if (type(filter) ~= "table") then return {} end

    return Database.getBans({
        license = NormaliseLicense(filter.license),
        text = type(filter.text) == "string" and filter.text ~= "" and filter.text:sub(1, 64) or nil,
        active = filter.active == true,
        offset = math.max(0, math.tointeger(filter.offset) or 0),
    })
end)

exports("getBan", Database.getBan)

exports("isCheatingReason", function(reason)
    return type(reason) == "string" and IsCheatingReason(reason:sub(1, 255))
end)

exports("getCheatingBans", function(since, banIds)
    local ids = {}

    if (type(banIds) == "table") then
        for i = 1, #banIds do
            ids[#ids + 1] = math.tointeger(banIds[i])
        end
    end

    return Database.getCheatingBans(math.tointeger(since) or os.time(), ids)
end)

exports("getAccountGroup", function(license)
    license = NormaliseLicense(license)
    if (not license) then return end

    local account = Database.getAccountBrief(license)

    return Config.Groups.order[GetLicenseRank(license, account and account.group_name)]
end)

exports("getWorld", function()
    return World
end)