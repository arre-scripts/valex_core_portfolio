local maxComponents = 12

local spawnResolver

local spawnResolverResource

function SetSpawnResolver(resolver, resource)
    spawnResolver = resolver
    spawnResolverResource = resource
end

function Valex.SetSpawnResolver(resolver)
    SetSpawnResolver(resolver, "valex_core")
end

AddEventHandler("onResourceStop", function(resource)
    if (resource ~= spawnResolverResource) then return end

    spawnResolver = nil
    spawnResolverResource = nil
end)

function ResolveSpawn(plyId, reason)
    if (not spawnResolver) then return Config.Spawn end

    local success, options = pcall(spawnResolver, plyId, reason)

    if (not success or type(options) ~= "table") then
        print(("^3[valex_core] spawn resolver of %s failed for %d (%s): %s^0"):format(spawnResolverResource, plyId, reason, tostring(options)))

        return Config.Spawn
    end

    return options
end

local function clampInteger(value, min, max, default)
    local number = math.type(value) and math.tointeger(math.floor(value))
    if (not number) then return default end

    return math.max(min, math.min(max, number))
end

local function readLoadout(loadoutRequest)
    local loadout, hashes = {}, {}
    if (type(loadoutRequest) ~= "table") then return loadout, hashes end

    for i = 1, #loadoutRequest do
        local entry = loadoutRequest[i]
        local weapon = type(entry) == "table" and Weapons[entry.weapon]

        if (weapon) then
            local components = {}

            if (type(entry.components) == "table") then
                for j = 1, math.min(#entry.components, maxComponents) do
                    if (type(entry.components[j]) == "string") then components[#components + 1] = entry.components[j] end
                end
            end

            loadout[#loadout + 1] = {weapon = entry.weapon, ammo = clampInteger(entry.ammo, 0, 9999, weapon.ammo), components = components}
            hashes[weapon.hash] = true
        end
    end

    return loadout, hashes
end

ReadLoadout = readLoadout

function ValexPlayer:spawn(options, isRespawn)
    if (type(options) ~= "table") then return false end

    local coords = options.coords
    if (type(coords) ~= "vector4") then return false end

    local bucket = options.bucket == nil and self.bucket or math.type(options.bucket) and math.tointeger(options.bucket)
    if (not bucket or bucket < 0) then return false end
    if (bucket ~= self.bucket) then self:setBucket(bucket) end

    local loadout, hashes = readLoadout(options.loadout)

    self.respawnToken += 1
    self.spawnToken += 1
    self.state = "spawning"
    self.loadout = hashes
    self.loadoutList = loadout
    self.protectedUntil = 0
    self.pendingProtection = clampInteger(options.protection, 0, 60000, 0)
    self.pendingRespawn = isRespawn == true
    self.lastAttacker = 0

    self.rounds = nil
    self.throws = nil
    self.blasts = nil

    GuardGrace(self)

    TriggerClientEvent("valex_core:Spawn", self.source, {
        token = self.spawnToken,
        coords = coords,
        loadout = loadout,
        armour = clampInteger(options.armour, 0, 100, 0),
        protection = self.pendingProtection,
        isRespawn = self.pendingRespawn,
    })

    return true
end

function ValexPlayer:setRespawnDelay(ms)
    if (ms == nil) then
        self.respawnDelay = nil

        return true
    end

    local delay = math.type(ms) and math.tointeger(math.floor(ms))
    if (not delay or delay < 0) then return false end

    self.respawnDelay = delay

    return true
end

function ScheduleRespawn(player, token)
    local plyId = player.source

    SetTimeout(player.respawnDelay or Config.Respawn.delay, function()
        if (Players[plyId] ~= player or player.respawnToken ~= token) then return end

        player:spawn(ResolveSpawn(plyId, "respawn"), true)
    end)
end

RegisterNetEvent("valex_core:SpawnDone", function(token)
    local plyId = source
    local player = Players[plyId]
    if (not player or player.state ~= "spawning" or token ~= player.spawnToken) then return end
    if (not IsWithinRateLimit(plyId, "valex_core:SpawnDone", Config.RateLimits.spawnDone[1], Config.RateLimits.spawnDone[2])) then return end

    player.state = "alive"
    player.protectedUntil = player.pendingProtection > 0 and GetGameTimer() + player.pendingProtection or 0

    GuardGrace(player)

    TriggerEvent("valex_core:PlayerSpawned", plyId, player.pendingRespawn)
end)

RegisterNetEvent("valex_core:ProtectionEnded", function()
    local player = Players[source]
    if (not player or player.protectedUntil == 0) then return end
    if (not IsWithinRateLimit(source, "valex_core:ProtectionEnded", Config.RateLimits.protection[1], Config.RateLimits.protection[2])) then return end

    player.protectedUntil = 0
end)