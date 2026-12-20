RegisterNetEvent("valex_core:Restore", function(health, armour)
    local ped = PlayerPedId()
    if (IsEntityDead(ped)) then return end
    if (health > 0) then SetEntityHealth(ped, math.min(200, GetEntityHealth(ped) + health)) end
    if (armour > 0) then SetPedArmour(ped, math.min(100, GetPedArmour(ped) + armour)) end
end)