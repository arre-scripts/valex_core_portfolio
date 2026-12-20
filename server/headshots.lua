HeadshotBuckets = {}

local setBy = {}

exports("setHeadshotsOnly", function(bucket, enabled)
    if (math.type(bucket) ~= "integer") then return false end

    HeadshotBuckets[bucket] = enabled == true or nil
    setBy[bucket] = enabled == true and (GetInvokingResource() or "valex_core") or nil

    return true
end)

AddEventHandler("onResourceStop", function(resource)
    for bucket, owner in pairs(setBy) do
        if (owner == resource) then
            HeadshotBuckets[bucket] = nil
            setBy[bucket] = nil
        end
    end
end)