local unarmedHash = 0xA2719263

local function isGun(weapon)
    local name = WeaponByHash[weapon]
    local info = name and Weapons[name]

    return info ~= nil and info.category ~= "melee"
end

local headComponent = 20

local hitPayload = {damage = 0, headshot = false, fatal = false}

function ValexPlayer:setCombat(options)
    if (options ~= nil and type(options) ~= "table") then return false end

    local team = options and options.team
    if (team ~= nil and type(team) ~= "string") then return false end

    self.combat = options ~= nil
    self.team = team

    TriggerClientEvent("valex_core:CombatChanged", self.source, self.combat)
    TriggerEvent("valex_core:CombatChanged", self.source, self.combat)

    return true
end

function ValexPlayer:heal(health, armour)
    if (self.state ~= "alive") then return false end

    local newHealth = 200
    local newArmour

    if (type(health) == "number") then newHealth = math.max(101, math.min(200, math.floor(health))) end
    if (type(armour) == "number") then newArmour = math.max(0, math.min(100, math.floor(armour))) end

    GuardHealed(self)

    TriggerClientEvent("valex_core:Heal", self.source, newHealth, newArmour)

    return true
end

function ValexPlayer:kill(keepCredit)
    if (self.state ~= "alive") then return false end

    if (not keepCredit) then self.lastAttacker = 0 end

    TriggerClientEvent("valex_core:Kill", self.source)

    return true
end

local function getVictim(attacker, netId, now)
    if (math.type(netId) ~= "integer" or netId == 0) then return end

    local entity = NetworkGetEntityFromNetworkId(netId)
    if (entity == 0 or not IsPedAPlayer(entity)) then return end

    local victim = Players[NetworkGetEntityOwner(entity)]
    if (not victim) then return false end

    if (victim.hidden) then
        GuardFlag(attacker, "hiddenTarget", victim.name)

        return false
    end

    if (victim.state ~= "alive" or not victim.combat or victim.protectedUntil > now or victim.bucket ~= attacker.bucket
        or (victim.team ~= nil and victim.team == attacker.team)) then return false end

    return victim
end

local function rememberHit(attacker, victim, weapon, headshot, now)
    victim.damagedBy[attacker.source] = now
    victim.lastAttacker = attacker.source
    victim.lastWeapon = weapon
    victim.lastHeadshot = headshot
    victim.lastHitAt = now
end

local victimList = {}
local noIds = {}

local function getVictims(attacker, data, weapon, now)
    local ids = type(data.hitGlobalIds) == "table" and data.hitGlobalIds or noIds
    local count = 0
    if (not GuardTargetCount(#ids, attacker)) then return end

    local single = getVictim(attacker, data.hitGlobalId, now)
    if (single == false) then return end

    if (single) then
        count = 1
        victimList[1] = single
    end

    for i = 1, #ids do
        if (ids[i] ~= data.hitGlobalId) then
            local victim = getVictim(attacker, ids[i], now)
            if (victim == false) then return end

            if (victim) then
                count += 1
                victimList[count] = victim
            end
        end
    end

    for i = 1, count do
        local victim = victimList[i]

        if (victim ~= attacker and not GuardHit(attacker, victim, weapon, data.weaponDamage, data.hitComponent, now)) then return end
    end

    return count
end

AddEventHandler("weaponDamageEvent", function(sender, data)
    local attacker = Players[tonumber(sender)]

    if (not attacker or attacker.state ~= "alive" or not attacker.combat or attacker.hidden) then
        CancelEvent()

        return
    end

    local weapon = data.weaponType & 0xFFFFFFFF

    if (weapon ~= unarmedHash and not attacker.loadout[weapon]) then
        CancelEvent()
        GuardWrongWeapon(attacker, weapon)

        return
    end

    if (data.hasActionResult and isGun(weapon)) then
        CancelEvent()

        return
    end

    local now = GetGameTimer()

    if (attacker.protectedUntil ~= 0) then attacker.protectedUntil = 0 end

    GuardShot(attacker, weapon, data.weaponDamage, now)

    if (HeadshotBuckets[attacker.bucket] and data.hitComponent ~= headComponent) then return CancelEvent() end

    local count = getVictims(attacker, data, weapon, now)

    if (not count) then
        CancelEvent()

        return
    end

    local headshot = data.hitComponent == headComponent

    for i = 1, count do
        local victim = victimList[i]

        if (victim ~= attacker) then
            rememberHit(attacker, victim, weapon, headshot, now)

            local victimPed = GetPlayerPed(victim.source)

            if (victimPed ~= 0) then
                local left = math.max(0, GetEntityHealth(victimPed) - 100) + GetPedArmour(victimPed)

                attacker.sessionDamage += math.floor(math.min(data.weaponDamage, left) + 0.5)
            end

            hitPayload.damage = data.weaponDamage
            hitPayload.shield = victimPed ~= 0 and GetPedArmour(victimPed) > 0
            hitPayload.headshot = headshot
            hitPayload.fatal = data.willKill
            hitPayload.victim = victim.source

            TriggerClientEvent("valex_core:HitDealt", attacker.source, hitPayload)
        end
    end
end)

local function getDistance(killer, victim)
    local killerPed = GetPlayerPed(killer.source)
    local victimPed = GetPlayerPed(victim.source)
    if (killerPed == 0 or victimPed == 0) then return 0.0 end

    return math.floor(#(GetEntityCoords(killerPed) - GetEntityCoords(victimPed)) * 10 + 0.5) / 10
end

local function triggerBucketEvent(bucket, eventName, payload)
    local packed = msgpack.pack_args(payload)
    local length = #packed

    for plyId, player in pairs(Players) do
        if (player.bucket == bucket) then TriggerClientEventInternal(eventName, plyId, packed, length) end
    end
end

local function finishDeath(victim, killer, weapon, headshot)
    local plyId = victim.source
    local victimStats = victim.stats
    local distance = killer and getDistance(killer, victim) or 0.0

    victimStats.deaths += 1
    victim.sessionDeaths += 1
    victim.streak = 0

    local now = GetGameTimer()

    for attackerId, hitAt in pairs(victim.damagedBy) do
        local helper = Players[attackerId]

        if (helper and helper ~= killer and helper ~= victim and now - hitAt <= Config.Respawn.killCreditWindow) then helper.sessionAssists += 1 end
    end

    victim.damagedBy = {}

    victim:markDirty()
    victim:sync("stats", victim:getClientStats())

    if (killer) then
        local killerStats = killer.stats

        killerStats.kills += 1
        killer.sessionKills += 1
        killer.streak += 1

        if (headshot) then killer.sessionHeadshots += 1 end

        if (headshot) then killerStats.headshots += 1 end
        if (killer.streak > killerStats.bestStreak) then killerStats.bestStreak = killer.streak end

        killer:markDirty()
        killer:sync("stats", killer:getClientStats())
    end

    victim.respawnToken += 1

    local token = victim.respawnToken

    TriggerEvent("valex_core:PlayerDied", plyId, {
        killerId = killer and killer.source,
        weapon = weapon,
        headshot = headshot,
        distance = distance,
        streak = killer and killer.streak or 0,
    })

    if (Players[plyId] ~= victim or victim.respawnToken ~= token) then return end

    TriggerClientEvent("valex_core:Died", plyId, {
        killerId = killer and killer.source,
        killerName = killer and killer.name,
        weapon = weapon,
        headshot = headshot,
        distance = distance,
        respawnDelay = victim.respawnDelay or Config.Respawn.delay,
    })

    if (killer) then
        TriggerClientEvent("valex_core:Killed", killer.source, {
            victimId = plyId,
            victimName = victim.name,
            weapon = weapon,
            headshot = headshot,
            streak = killer.streak,
        })
    end

    triggerBucketEvent(victim.bucket, "valex_core:KillFeed", {
        killerId = killer and killer.source,
        killerName = killer and killer.name,
        victimId = plyId,
        victimName = victim.name,
        weapon = weapon,
        headshot = headshot,
    })

    ScheduleRespawn(victim, token)
end

local function confirmDeath(victim, attempt, killer, weapon, headshot)
    if (Players[victim.source] ~= victim or victim.state ~= "dead") then return end

    local ped = GetPlayerPed(victim.source)

    if (ped == 0 or GetEntityHealth(ped) <= 100) then
        finishDeath(victim, killer, weapon, headshot)

        return
    end

    if (attempt >= 4) then

        finishDeath(victim, nil, weapon, false)

        return
    end

    SetTimeout(250, function()
        confirmDeath(victim, attempt + 1, killer, weapon, headshot)
    end)
end

RegisterNetEvent("valex_core:ReportDeath", function(cause)
    local plyId = source
    local victim = Players[plyId]
    if (not victim or victim.state ~= "alive") then return end
    if (not IsWithinRateLimit(plyId, "valex_core:ReportDeath", Config.RateLimits.death[1], Config.RateLimits.death[2])) then return end

    victim.state = "dead"

    local killer = Players[victim.lastAttacker]
    local credited = killer and killer ~= victim and GetGameTimer() - victim.lastHitAt <= Config.Respawn.killCreditWindow
    local weapon = math.type(cause) == "integer" and cause & 0xFFFFFFFF or 0

    victim.lastAttacker = 0

    if (credited) then
        confirmDeath(victim, 0, killer, victim.lastWeapon, victim.lastHeadshot)

        return
    end

    confirmDeath(victim, 0, nil, weapon, false)
end)

Valex.RegisterCallback("valex_core:GetScoreboard", function(plyId)
    local bucket = Players[plyId].bucket
    local rows = {}
    local online = 0

    for targetPlyId, player in pairs(Players) do
        online += 1

        if (player.bucket == bucket and not player.hidden) then
            rows[#rows + 1] = {
                id = targetPlyId,
                name = player.name,
                kills = player.sessionKills,
                deaths = player.sessionDeaths,
                assists = player.sessionAssists,
                damage = player.sessionDamage,
                headshots = player.sessionHeadshots,
                streak = player.streak,

                rank = Player(targetPlyId).state.rankedTier,
                ping = GetPlayerPing(targetPlyId),
                team = player.team,
            }
        end
    end

    table.sort(rows, function(a, b)
        if (a.kills ~= b.kills) then return a.kills > b.kills end
        if (a.deaths ~= b.deaths) then return a.deaths < b.deaths end

        return a.id < b.id
    end)

    return {online = online, rows = rows}
end, Config.RateLimits.scoreboard)

local leaderboardCache
local leaderboardCachedAt = 0

Valex.RegisterCallback("valex_core:GetLeaderboard", function()
    if (not leaderboardCache or os.time() - leaderboardCachedAt >= Config.LeaderboardCache) then
        local rows = Database.getLeaderboard()

        leaderboardCache = rows
        leaderboardCachedAt = os.time()
    end

    return leaderboardCache
end, Config.RateLimits.leaderboard)