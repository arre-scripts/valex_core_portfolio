local guard = Config.Guard

local headComponent = 20

local maxHitTargets = 8

local minAimDistance = 8.0

local modifierTolerance = 0.001

local queue = {}

local categoryByHash = {}

for _, weapon in pairs(Weapons) do
    categoryByHash[weapon.hash] = weapon.category
end

function NewGuardState()
    return {
        gExempt = false,
        gGraceUntil = 0,
        gLastPos = nil,
        gSpeedTicks = 0,
        gStateTicks = {invisible = 0, invincible = 0, superJump = 0, modifiers = 0},
        gLastHealth = -1,
        gHealAt = 0,
        gTaken = 0,
        gTakenStart = 0,
        gTakenHp = 0,
        gWindowStart = 0,
        gWindowHits = 0,
        gHits = 0,
        gHeadHits = 0,
        gAimSum = 0.0,
        gAimCount = 0,
        gOffCamera = 0,
        gStatNext = guard.statHits,
        gSpamCount = 0,
        gSpamStart = 0,
        gBoomCount = 0,
        gBoomStart = 0,
        gFlagAt = {},
    }
end

function GuardFlag(player, id, detail)
    local now = GetGameTimer()
    local last = player.gFlagAt[id]
    if (last and now - last < 1000) then return end
    if (#queue >= guard.queueSize) then return end

    player.gFlagAt[id] = now

    queue[#queue + 1] = {plyId = player.source, license = player.license, name = player.name, id = id, detail = detail}
end

function GuardGrace(player, ms)
    player.gGraceUntil = GetGameTimer() + (ms or guard.moveGrace)
    player.gLastPos = nil
    player.gSpeedTicks = 0

    GuardHealed(player)
end

function GuardHealed(player)
    player.gHealAt = GetGameTimer()
    player.gLastHealth = -1
    player.gTakenStart = 0
end

function GuardWrongWeapon(player, weapon)

    local name = WeaponByHash[weapon]
    if (not name) then return end

    GuardFlag(player, "weapon", name)
end

function GuardSpam(player)
    local now = GetGameTimer()

    if (now - player.gSpamStart > guard.spamWindow) then
        player.gSpamStart = now
        player.gSpamCount = 0
    end

    player.gSpamCount += 1

    if (player.gSpamCount == guard.spamCount) then GuardFlag(player, "spam", tostring(guard.spamCount)) end
end

function GuardExplosion(player)
    local now = GetGameTimer()

    if (now - player.gBoomStart > guard.explosionWindow) then
        player.gBoomStart = now
        player.gBoomCount = 0
    end

    player.gBoomCount += 1

    if (player.gBoomCount == guard.explosionCount) then GuardFlag(player, "explosions", tostring(guard.explosionCount)) end
end

function GuardTargetCount(count, attacker)
    if (count <= maxHitTargets) then return true end

    GuardFlag(attacker, "multiHit", tostring(count))

    return false
end

local function getAimOffset(plyId, from, to, distance)
    local rotation = GetPlayerCameraRotation(plyId)
    local pitch, yaw = math.rad(rotation.x), math.rad(rotation.z)
    local cosPitch = math.cos(pitch)
    local dot = (-math.sin(yaw) * cosPitch * (to.x - from.x) + math.cos(yaw) * cosPitch * (to.y - from.y) + math.sin(pitch) * (to.z - from.z)) / distance

    return math.deg(math.acos(math.max(-1.0, math.min(1.0, dot))))
end

local gunHits = 0

function SetGunStats(stats)
    if (type(stats) ~= "table") then return end

    local damage, fireRate = tonumber(stats.damage), tonumber(stats.fireRate)

    if (damage and damage > 0) then guard.gun.damage = damage end
    if (fireRate and fireRate > 0) then guard.gun.fireRate = fireRate end

    gunHits = math.ceil(guard.gun.fireRate / 60) + guard.fireRateSlack
end

local function pullGunStats()
    if (GetResourceState("valex_weapons") ~= "started") then return end

    local ok, stats = pcall(function() return exports.valex_weapons:getStats() end)

    if (ok) then SetGunStats(stats) end
end

SetGunStats(guard.gun)
pullGunStats()

AddEventHandler("onResourceStart", function(resource)
    if (resource == "valex_weapons") then pullGunStats() end
end)

local function countFireRate(attacker, limit, label, now)
    if (now - attacker.gWindowStart >= 1000) then
        attacker.gWindowStart = now
        attacker.gWindowHits = 0
    end

    attacker.gWindowHits += 1

    if (attacker.gWindowHits == limit + 1) then GuardFlag(attacker, "fireRate", ("%d/s %s"):format(limit + 1, label)) end
end

function GuardShot(attacker, weapon, damage, now)
    local category = categoryByHash[weapon] or "melee"

    if (category == "melee") then
        countFireRate(attacker, guard.melee.hits, "melee", now)

        if (damage > guard.melee.damage) then GuardFlag(attacker, "damage", ("%d melee"):format(math.floor(damage))) end

        return
    end

    if (category ~= "shotgun") then countFireRate(attacker, gunHits, "gun", now) end

    if (damage > guard.gun.damage * guard.headshotFactor) then GuardFlag(attacker, "damage", ("%d %s"):format(math.floor(damage), WeaponByHash[weapon] or category)) end
end

function GuardHit(attacker, victim, weapon, damage, component, now)
    local category = categoryByHash[weapon] or "melee"
    local attackerPed, victimPed = GetPlayerPed(attacker.source), GetPlayerPed(victim.source)
    if (attackerPed == 0 or victimPed == 0) then return true end

    local from, to = GetEntityCoords(attackerPed), GetEntityCoords(victimPed)
    local distance = #(to - from)
    local range = guard.range[category] or guard.range.melee

    if (distance > range) then
        GuardFlag(attacker, "range", ("%dm %s"):format(math.floor(distance), WeaponByHash[weapon] or category))

        return false
    end

    if (not HeadshotBuckets[attacker.bucket]) then
        attacker.gHits += 1

        if (component == headComponent) then attacker.gHeadHits += 1 end
    end

    if (category ~= "melee" and category ~= "shotgun" and distance >= minAimDistance) then
        local offset = getAimOffset(attacker.source, from, to, distance)

        attacker.gAimSum += offset
        attacker.gAimCount += 1

        if (offset > guard.offCameraAngle) then attacker.gOffCamera += 1 end
    end

    if (victim.gTakenStart == 0) then
        victim.gTakenStart = now
        victim.gTaken = 0
        victim.gTakenHp = GetEntityHealth(victimPed) + GetPedArmour(victimPed)
    end

    victim.gTaken += damage

    return true
end

local function countState(player, key, active, detail)
    local ticks = player.gStateTicks

    if (not active) then
        ticks[key] = 0

        return
    end

    ticks[key] += 1

    if (ticks[key] == guard.stateTicks) then GuardFlag(player, key, detail) end
end

local function checkModifiers(player, plyId)
    local damage = GetPlayerWeaponDamageModifier(plyId)
    local melee = GetPlayerMeleeWeaponDamageModifier(plyId)
    local defense = GetPlayerWeaponDefenseModifier(plyId)
    local raised = damage > 1.0 + modifierTolerance or melee > 1.0 + modifierTolerance
        or (defense > 0.0 and math.abs(defense - 1.0) > modifierTolerance)

    countState(player, "modifiers", raised, ("%.2f %.2f %.2f"):format(damage, melee, defense))
end

local function checkHealth(player, ped, now)
    local health, armour = GetEntityHealth(ped), GetPedArmour(ped)
    local total = health + armour
    local last = player.gLastHealth

    player.gLastHealth = total

    if (health > 200 or armour > 100 or GetEntityMaxHealth(ped) > 200) then GuardFlag(player, "health", ("%d %d"):format(health, armour)) end
    if (not player.combat) then return end

    if (last >= 0 and total > last + 5 and now - player.gHealAt > 3000) then GuardFlag(player, "regen", ("%d to %d"):format(last, total)) end

    if (player.gTakenStart ~= 0 and now - player.gTakenStart >= guard.noDamageWindow) then
        if (player.gTaken >= guard.noDamageAmount and total >= player.gTakenHp) then
            GuardFlag(player, "noDamage", ("%d taken"):format(math.floor(player.gTaken)))
        end

        player.gTakenStart = 0
    end
end

local function checkMovement(player, ped, now)
    local coords = GetEntityCoords(ped)
    local last = player.gLastPos

    player.gLastPos = coords

    if (not last or now < player.gGraceUntil or GetVehiclePedIsIn(ped, false) ~= 0) then return end

    local dx, dy = coords.x - last.x, coords.y - last.y
    local distance = math.sqrt(dx * dx + dy * dy)
    local speed = distance * 1000 / guard.tickMs

    if (distance >= guard.teleportDistance and GetPlayerPing(player.source) < 400) then
        GuardFlag(player, "teleport", ("%dm"):format(math.floor(distance)))

        player.gSpeedTicks = 0

        return
    end

    if (speed <= guard.maxSpeed) then
        player.gSpeedTicks = 0

        return
    end

    player.gSpeedTicks += 1

    if (player.gSpeedTicks == guard.speedTicks) then GuardFlag(player, "speed", ("%.1f m/s"):format(speed)) end
end

local function checkStatistics(player)
    if (player.gHits < player.gStatNext) then return end

    player.gStatNext += guard.statHits

    local hits = player.gHits

    if (player.gHeadHits / hits > guard.headshotShare) then GuardFlag(player, "headshotRate", ("%d%% of %d"):format(math.floor(player.gHeadHits * 100 / hits), hits)) end
    if (player.gAimCount < guard.statHits) then return end

    local mean = player.gAimSum / player.gAimCount

    if (mean < guard.aimOffset) then GuardFlag(player, "aimLock", ("%.2f deg"):format(mean)) end
    if (player.gOffCamera / player.gAimCount > guard.offCameraShare) then GuardFlag(player, "offCamera", ("%d of %d"):format(player.gOffCamera, player.gAimCount)) end
end

local function checkPlayer(plyId, player, now)
    local ped = GetPlayerPed(plyId)
    if (ped == 0) then return end

    checkStatistics(player)

    if (player.state ~= "alive" or player.hidden or player.gExempt) then
        player.gLastPos = nil
        player.gLastHealth = -1

        return
    end

    checkMovement(player, ped, now)

    if (now < player.gGraceUntil) then return end

    countState(player, "invisible", not IsEntityVisible(ped), "invisible")
    countState(player, "invincible", GetPlayerInvincible(plyId) == true, "invincible")
    countState(player, "superJump", IsPlayerUsingSuperJump(plyId) == true, "super jump")
    checkModifiers(player, plyId)
    checkHealth(player, ped, now)
end

local function flush()
    if (#queue == 0) then return end

    local flags = queue

    queue = {}

    TriggerEvent("valex_core:GuardFlags", flags)
end

CreateThread(function()
    while (true) do
        Wait(guard.tickMs)

        local now = GetGameTimer()

        for plyId, player in pairs(Players) do
            checkPlayer(plyId, player, now)
        end

        flush()
    end
end)

function GetGuardStats(plyId)
    local player = Players[plyId]
    if (not player) then return end

    return {
        hits = player.gHits,
        headHits = player.gHeadHits,
        aimMean = player.gAimCount > 0 and player.gAimSum / player.gAimCount or nil,
        aimCount = player.gAimCount,
        offCamera = player.gOffCamera,
    }
end