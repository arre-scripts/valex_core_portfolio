local configuredBuckets = {}

function ConfigureBucket(bucket)
    if (configuredBuckets[bucket]) then return end

    configuredBuckets[bucket] = true

    SetRoutingBucketPopulationEnabled(bucket, false)
    SetRoutingBucketEntityLockdownMode(bucket, "strict")
end

ConfigureBucket(0)

function ValexPlayer:setBucket(value)
    local bucket = math.type(value) and math.tointeger(value)
    if (not bucket or bucket < 0) then return false end

    ConfigureBucket(bucket)
    SetPlayerRoutingBucket(self.source, bucket)

    local changed = self.bucket ~= bucket

    self.bucket = bucket
    self.lastAttacker = 0

    GuardGrace(self)

    if (changed) then TriggerEvent("valex_core:BucketChanged", self.source, bucket) end

    return true
end

function ValexPlayer:getBucket()
    return self.bucket
end