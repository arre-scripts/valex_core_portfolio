local function getSender(sender)
    return Players[tonumber(sender)]
end

local function refuseScripted(name)

    AddEventHandler(name, function(sender)
        CancelEvent()

        local player = getSender(sender)
        if (player) then GuardFlag(player, "netEvent", name) end
    end)
end

local smokeExplosion = 20

local function refuseExplosion(sender, data)

    if (data and data.explosionType == smokeExplosion) then
        CancelEvent()

        return
    end

    local player = getSender(sender)
    if (player and data and data.explosionType and AllowExplosion(player, data)) then return end

    CancelEvent()

    if (player) then GuardExplosion(player) end
end

AddEventHandler("explosionEvent", refuseExplosion)
AddEventHandler("fireEvent", refuseExplosion)

AddEventHandler("ptFxEvent", function()
    CancelEvent()
end)

refuseScripted("giveWeaponEvent")
refuseScripted("removeWeaponEvent")
refuseScripted("removeAllWeaponsEvent")
refuseScripted("clearPedTasksEvent")
refuseScripted("givePedScriptedTaskEvent")