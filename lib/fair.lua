Fair = {}
Fair.__index = Fair

function Fair.new(rules)
    return setmetatable({rules = rules, kills = {}, matches = {}}, Fair)
end

function Fair:isCountingBucket(bucket)
    for i = 1, #self.rules.buckets do
        local range = self.rules.buckets[i]
        if (bucket >= range[1] and bucket <= range[2]) then return true end
    end

    return false
end

function Fair:isCounting(plyId)
    return self:isCountingBucket(GetPlayerRoutingBucket(plyId))
end

function Fair:isWithinVictimLimit(killerId, victimId)
    local limit = self.rules.sameVictim
    local victims = self.kills[killerId] or {}
    local entry = victims[victimId]
    local now = os.time()

    self.kills[killerId] = victims

    if (not entry or entry.endsAt <= now) then
        victims[victimId] = {count = 1, endsAt = now + limit.window}

        return true
    end

    entry.count += 1

    return entry.count <= limit.count
end

function Fair:countKill(killerId, victimId)
    if (not self:isCounting(killerId)) then return false end

    self:markActive(killerId)

    return self:isWithinVictimLimit(killerId, victimId)
end

function Fair:startMatch(plyId)
    self.matches[plyId] = {since = os.time(), isActive = false, hasWon = false}
end

local function matchOf(self, plyId)
    local match = self.matches[plyId]
    if (match) then return match end

    self:startMatch(plyId)

    return self.matches[plyId]
end

function Fair:markActive(plyId)
    if (self:isCounting(plyId)) then matchOf(self, plyId).isActive = true end
end

function Fair:markWon(plyId)
    matchOf(self, plyId).hasWon = true
end

function Fair:finishMatch(plyId, isRanked)
    local match = matchOf(self, plyId)
    local isCounted = match.isActive and (isRanked or (self:isCounting(plyId) and os.time() - match.since >= (self.rules.minMatchSeconds or 0)))

    self:startMatch(plyId)

    return isCounted, isCounted and match.hasWon
end

function Fair:forget(plyId)
    self.kills[plyId] = nil
    self.matches[plyId] = nil

    for _, victims in pairs(self.kills) do
        victims[plyId] = nil
    end
end