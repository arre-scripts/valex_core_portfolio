PublicMethods.getLoadout = true
PublicMethods.allowWeapons = true
PublicMethods.setRounds = true
PublicMethods.setThrows = true
PublicMethods.restore = true

local sameShotMs = 50

local spareHits = 5

local fuseMs = 10000

local blastRadius = 10.0
local throwRange = 120.0

local explosionByWeapon = {
    [joaat("WEAPON_GRENADE") & 0xFFFFFFFF] = 0,
}

function ValexPlayer:getLoadout()
    return self.loadoutList
end

function ValexPlayer:allowWeapons(names)
    for i = 1, #names do
        local weapon = Weapons[names[i]]

        if (weapon and not self.loadout[weapon.hash]) then
            self.loadout[weapon.hash] = true
            self.loadoutList[#self.loadoutList + 1] = {weapon = names[i], ammo = weapon.ammo, components = {}}
        end
    end
end

function ValexPlayer:setRounds(rounds)
    self.rounds = {}

    for name, count in pairs(rounds) do
        local weapon = Weapons[name]
        if (weapon) then self.rounds[weapon.hash] = count end
    end
end

function ValexPlayer:setThrows(throws)
    self.throws = {}

    for name, count in pairs(throws) do
        self.throws[joaat(name) & 0xFFFFFFFF] = count
    end
end

function ValexPlayer:restore(health, armour)
    if (self.state ~= "alive") then return false end

    GuardHealed(self)

    TriggerClientEvent("valex_core:Restore", self.source, health, armour)

    return true
end

AddEventHandler("weaponDamageEvent", function(sender, data)
    if (WasEventCanceled()) then return end

    local player = Players[tonumber(sender)]
    local rounds = player and player.rounds
    local weapon = data.weaponType & 0xFFFFFFFF
    local left = rounds and rounds[weapon]
    if (not left) then return end

    local now = GetGameTimer()

    if (now - (player.shotAt or 0) >= sameShotMs) then
        player.shotAt = now
        rounds[weapon] = left - 1
    end

    if (left > -spareHits) then return end

    CancelEvent()
    GuardFlag(player, "ammo", WeaponByHash[weapon])
end)

AddEventHandler("startProjectileEvent", function(sender, data)
    local player = Players[tonumber(sender)]
    local weapon = data.weaponHash & 0xFFFFFFFF
    local left = player and player.throws and player.throws[weapon] or 0

    if (left <= 0 or player.state ~= "alive" or not player.combat) then
        CancelEvent()

        return
    end

    player.throws[weapon] = left - 1
    player.blasts = player.blasts or {}
    player.protectedUntil = 0

    if (explosionByWeapon[weapon]) then
        player.blasts[#player.blasts + 1] = {weapon = weapon, type = explosionByWeapon[weapon], endsAt = GetGameTimer() + fuseMs}
    end

    TriggerEvent("valex_core:Thrown", player.source, weapon)
end)

local function takeBlast(player, explosionType)
    local blasts = player.blasts
    local now = GetGameTimer()

    for i = 1, blasts and #blasts or 0 do
        local blast = blasts[i]

        if (blast.type == explosionType and blast.endsAt >= now) then
            table.remove(blasts, i)

            return blast.weapon
        end
    end
end

function AllowExplosion(player, data)
    if (not player.combat or (data.damageScale or 1.0) > 1.01) then return false end

    local ped = GetPlayerPed(player.source)
    local at = vec3(data.posX, data.posY, data.posZ)
    if (ped == 0 or #(GetEntityCoords(ped) - at) > throwRange) then return false end

    local weapon = takeBlast(player, data.explosionType)
    if (not weapon) then return false end

    for plyId, victim in pairs(Players) do
        local isEnemy = victim ~= player and victim.bucket == player.bucket and victim.combat and (not victim.team or victim.team ~= player.team)
        local victimPed = isEnemy and victim.state == "alive" and GetPlayerPed(plyId) or 0

        if (victimPed ~= 0 and #(GetEntityCoords(victimPed) - at) <= blastRadius) then
            victim.lastAttacker = player.source
            victim.lastWeapon = weapon
            victim.lastHeadshot = false
            victim.lastHitAt = GetGameTimer()
        end
    end

    return true
end