local unarmedHash = 0xA2719263

local hiddenHudComponents = {2, 3, 4, 6, 7, 8, 9, 13, 20}

local dispatchServiceCount = 15

function SetWorld(world)
    ClearOverrideWeather()
    SetWeatherTypeNowPersist(world.weather)
    SetOverrideWeather(world.weather)
    SetRainLevel(-1.0)
    NetworkOverrideClockTime(world.hour, world.minute, 0)
    PauseClock(true)
end

function ApplyWorldRules()
    local playerId = PlayerId()

    SetMaxWantedLevel(0)
    SetPlayerWantedLevel(playerId, 0, false)
    SetPlayerWantedLevelNow(playerId, false)
    SetDispatchCopsForPlayer(playerId, false)
    SetPoliceIgnorePlayer(playerId, true)
    SetAudioFlag("PoliceScannerDisabled", true)

    for i = 1, dispatchServiceCount do
        EnableDispatchService(i, false)
    end

    NetworkSetFriendlyFireOption(true)
    SetFadeOutAfterDeath(false)
    SetFadeOutAfterArrest(false)
    DisableIdleCamera(true)
    DisableVehiclePassengerIdleCamera(true)

    SetWeatherOwnedByNetwork(false)
    SetWorld(Config.World)

    DisplayCash(false)
    DisplayAreaName(false)

    for i = 1, #hiddenHudComponents do
        SetHudComponentPosition(hiddenHudComponents[i], 2.0, 2.0)
    end
end

RegisterNetEvent("valex_core:World", function(world)
    if (type(world) ~= "table") then return end

    SetWorld(world)
end)

CreateThread(function()
    local lastWeapon

    while (true) do
        Wait(Config.Client.pollInterval)

        local hash = GetSelectedPedWeapon(PlayerPedId()) & 0xFFFFFFFF
        local weapon = hash ~= unarmedHash and hash or nil

        if (weapon ~= lastWeapon) then
            lastWeapon = weapon

            TriggerEvent("valex_core:WeaponChanged", weapon)
        end

        CheckDeath()

        if (Config.World.infiniteStamina) then RestorePlayerStamina(PlayerId(), 1.0) end
    end
end)