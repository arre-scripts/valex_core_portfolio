local fadeMs = 250
local fadeTimeout = 2000
local collisionTimeout = 5000
local deathResendMs = 5000

local unarmedHash = 0xA2719263

local pendingSpawn
local isSpawning = false
local lookApplied = false
local loadingScreenClosed = false
local deathReportedAt = 0
local protectedUntil = 0
local isFrozen = false

local function fadeOut()
    if (IsScreenFadedOut()) then return end

    DoScreenFadeOut(fadeMs)

    local startedAt = GetGameTimer()
    while (not IsScreenFadedOut() and GetGameTimer() - startedAt < fadeTimeout) do
        Wait(0)
    end
end

local function applyDefaultLook()
    local model = joaat(Config.DefaultModel)

    RequestModel(model)

    local startedAt = GetGameTimer()
    while (not HasModelLoaded(model) and GetGameTimer() - startedAt < collisionTimeout) do
        Wait(0)
    end

    if (not HasModelLoaded(model)) then return end

    SetPlayerModel(PlayerId(), model)
    SetPedDefaultComponentVariation(PlayerPedId())
    SetModelAsNoLongerNeeded(model)
end

local function applyLook()
    if (GetResourceState("valex_appearance") ~= "started") then
        applyDefaultLook()

        return
    end

    local success, err = pcall(exports.valex_appearance.applySkin, exports.valex_appearance, Valex.PlayerData.skin)
    if (not success) then print(("^3[valex_core] applySkin failed: %s^0"):format(err)) end
end

local function placePed(ped, coords)
    RequestCollisionAtCoord(coords.x, coords.y, coords.z)
    SetEntityCoordsNoOffset(ped, coords.x, coords.y, coords.z, false, false, false)
    SetEntityHeading(ped, coords.w)

    local startedAt = GetGameTimer()
    while (not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() - startedAt < collisionTimeout) do
        RequestCollisionAtCoord(coords.x, coords.y, coords.z)

        Wait(0)
    end
end

local function setPedRules(ped)
    local playerId = PlayerId()

    SetEntityMaxHealth(ped, 200)
    SetEntityHealth(ped, 200)
    SetPedDropsWeaponsWhenDead(ped, false)
    SetCanAttackFriendly(ped, true, false)
    SetPlayerHealthRechargeMultiplier(playerId, 0.0)

    if (Config.World.infiniteStamina) then
        SetPlayerMaxStamina(playerId, 100000.0)
        SetPlayerStamina(playerId, 100000.0)
    end
end

local function arm(ped, loadout)
    RemoveAllPedWeapons(ped, true)

    for i = 1, #loadout do
        local entry = loadout[i]
        local weapon = Weapons[entry.weapon]

        if (weapon) then
            GiveWeaponToPed(ped, weapon.hash, entry.ammo, false, i == 1)

            for j = 1, #entry.components do
                GiveWeaponComponentToPed(ped, weapon.hash, joaat(entry.components[j]))
            end
        end
    end

    if (#loadout == 0) then SetCurrentPedWeapon(ped, unarmedHash, true) end
end

ArmPed = arm

local function watchProtection(ms)
    protectedUntil = GetGameTimer() + ms

    CreateThread(function()
        local endsAt = protectedUntil

        while (protectedUntil == endsAt and GetGameTimer() < endsAt) do
            if (IsPedShooting(PlayerPedId())) then
                TriggerServerEvent("valex_core:ProtectionEnded")

                return
            end

            Wait(0)
        end
    end)
end

local function runSpawn(spawn)
    local coords = spawn.coords

    fadeOut()

    if (not lookApplied) then
        lookApplied = true

        applyLook()
    end

    local ped = PlayerPedId()

    if (IsEntityDead(ped)) then
        NetworkResurrectLocalPlayer(coords.x, coords.y, coords.z, coords.w, 0, false)

        ped = PlayerPedId()
    end

    FreezeEntityPosition(ped, true)
    ClearPedTasksImmediately(ped)

    placePed(ped, coords)
    setPedRules(ped)

    SetPedArmour(ped, spawn.armour)
    ClearPedBloodDamage(ped)

    arm(ped, spawn.loadout)

    FreezeEntityPosition(ped, isFrozen)
    SetEntityVisible(ped, true, false)
    SetEntityCollision(ped, true, true)
    SetPlayerControl(PlayerId(), true, 0)

    if (not loadingScreenClosed) then
        loadingScreenClosed = true

        ShutdownLoadingScreen()
        ShutdownLoadingScreenNui()
    end

    DoScreenFadeIn(fadeMs)

    deathReportedAt = 0
    protectedUntil = 0

    TriggerServerEvent("valex_core:SpawnDone", spawn.token)
    TriggerEvent("valex_core:Spawned", spawn.isRespawn)

    if (spawn.protection > 0) then watchProtection(spawn.protection) end
end

RegisterNetEvent("valex_core:Spawn", function(spawn)
    pendingSpawn = spawn

    if (isSpawning) then return end

    isSpawning = true

    CreateThread(function()
        while (pendingSpawn) do
            local current = pendingSpawn

            pendingSpawn = nil

            runSpawn(current)
        end

        isSpawning = false
    end)
end)

function CheckDeath()
    if (isSpawning) then return end

    local ped = PlayerPedId()
    if (not IsEntityDead(ped)) then return end

    local now = GetGameTimer()
    if (deathReportedAt ~= 0 and now - deathReportedAt < deathResendMs) then return end

    deathReportedAt = now

    TriggerServerEvent("valex_core:ReportDeath", GetPedCauseOfDeath(ped) & 0xFFFFFFFF)
end

AddEventHandler("gameEventTriggered", function(name, args)
    if (name ~= "CEventNetworkEntityDamage" or args[1] ~= PlayerPedId()) then return end

    CheckDeath()
end)

RegisterNetEvent("valex_core:Heal", function(health, armour)
    local ped = PlayerPedId()

    SetEntityHealth(ped, health)

    if (armour) then SetPedArmour(ped, armour) end
end)

RegisterNetEvent("valex_core:Kill", function()
    SetEntityHealth(PlayerPedId(), 0)
end)

RegisterNetEvent("valex_core:Freeze", function(frozen)
    isFrozen = frozen == true

    FreezeEntityPosition(PlayerPedId(), isFrozen)
end)