RegisterNetEvent("valex_core:SetLoadout", function(loadout)
    if (type(loadout) ~= "table") then return end

    local ped = PlayerPedId()
    if (IsEntityDead(ped)) then return end

    ArmPed(ped, loadout)
end)