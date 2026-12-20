PublicMethods.setLoadout = true

function ValexPlayer:setLoadout(loadoutRequest)
    if (self.state ~= "alive") then return false end

    local loadout, hashes = ReadLoadout(loadoutRequest)

    for hash in pairs(self.loadout) do
        hashes[hash] = true
    end

    self.loadout = hashes
    self.loadoutList = loadout

    TriggerClientEvent("valex_core:SetLoadout", self.source, loadout)
    TriggerEvent("valex_core:LoadoutChanged", self.source, loadout)

    return true
end