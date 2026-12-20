ValexPlayer = {}
ValexPlayer.__index = ValexPlayer

Players = {}

PlayersByLicense = {}

PublicMethods = {
    getMoney = true, setMoney = true, addMoney = true, removeMoney = true, save = true,
    getGroup = true, setGroup = true, hasGroup = true,
    getMeta = true, setMeta = true,
    getSkin = true, setSkin = true,
    getStats = true, resetSession = true,
    spawn = true, setCombat = true, setRespawnDelay = true,
    setBucket = true, getBucket = true,
    isDead = true, heal = true, kill = true,
    notify = true, kick = true,
    isOnDuty = true, setDuty = true, setHidden = true, isHidden = true, setGuardExempt = true,
    setFrozen = true, isFrozen = true, resetStats = true, getPosition = true, teleport = true,
}

local maxMoney = 4294967295

local function toAmount(value, allowZero)
    local amount = math.type(value) and math.tointeger(value)
    if (not amount) then return end
    if (amount < 0 or amount > maxMoney) then return end
    if (amount == 0 and not allowZero) then return end

    return amount
end

function ValexPlayer.new(dbRow, plyId)
    local now = os.time()
    local skin = dbRow.skin and json.decode(dbRow.skin)
    local meta = dbRow.meta and json.decode(dbRow.meta)

    local player = {
        source = plyId,
        id = dbRow.id,
        license = dbRow.license,
        name = dbRow.name,
        fivemName = (GetPlayerName(plyId) or ""):sub(1, 64),
        group = GroupRank[Config.Groups.renamed[dbRow.group_name] or dbRow.group_name] and (Config.Groups.renamed[dbRow.group_name] or dbRow.group_name)
            or Config.Groups.default,
        money = dbRow.money,
        skin = type(skin) == "table" and skin or nil,
        skinJson = type(skin) == "table" and dbRow.skin or nil,
        meta = type(meta) == "table" and meta or {},
        metaChanged = false,
        metaJson = dbRow.meta,
        stats = {
            kills = dbRow.kills,
            deaths = dbRow.deaths,
            headshots = dbRow.headshots,
            bestStreak = dbRow.best_streak,
            playtime = dbRow.playtime,
        },
        streak = 0,
        sessionKills = 0,
        sessionDeaths = 0,
        sessionAssists = 0,
        sessionDamage = 0,
        sessionHeadshots = 0,
        damagedBy = {},
        sessionStart = now,
        dirty = false,
        lastSave = now,
        bucket = GetPlayerRoutingBucket(plyId),
        state = "spawning",
        combat = false,
        team = nil,
        protectedUntil = 0,
        pendingProtection = 0,
        pendingRespawn = false,
        respawnDelay = nil,
        loadout = {},
        loadoutList = {},
        spawnToken = 0,
        respawnToken = 0,
        lastAttacker = 0,
        lastWeapon = 0,
        lastHeadshot = false,
        lastHitAt = 0,
        duty = false,
        hidden = false,
        frozen = false,
        returnTo = nil,
    }

    for key, value in pairs(NewGuardState()) do
        player[key] = value
    end

    return setmetatable(player, ValexPlayer)
end

function ValexPlayer:sync(key, value)
    TriggerClientEvent("valex_core:DataChanged", self.source, key, value)
end

function ValexPlayer:markDirty()
    self.dirty = true
end

function ValexPlayer:getClientData()
    return {
        id = self.id,
        name = self.name,
        money = self.money,
        group = self:getGroup(),
        duty = self.duty,
        skin = self.skin,
        stats = self:getClientStats(),
    }
end

function ValexPlayer:getClientStats()
    local stats = self.stats

    return {
        kills = stats.kills,
        deaths = stats.deaths,
        headshots = stats.headshots,
        bestStreak = stats.bestStreak,
    }
end

function ValexPlayer:getMoney()
    return self.money
end

function ValexPlayer:setMoney(value, reason)
    local amount = toAmount(value, true)
    if (not amount) then return false end

    local delta = amount - self.money

    self.money = amount

    self:markDirty()
    self:sync("money", amount)

    if (delta ~= 0) then TriggerEvent("valex_core:MoneyChanged", self.source, delta, amount, reason) end

    return true
end

function ValexPlayer:addMoney(value, reason)
    local amount = toAmount(value, false)
    if (not amount) then return false end
    if (self.money + amount > maxMoney) then return false end

    return self:setMoney(self.money + amount, reason)
end

function ValexPlayer:removeMoney(value, reason)
    local amount = toAmount(value, false)
    if (not amount) then return false end
    if (self.money < amount) then return false end

    return self:setMoney(self.money - amount, reason)
end

function ValexPlayer:save()
    Database.savePlayer(self)
end

function ValexPlayer:getGroup()
    local order = Config.Groups.order
    local group = self.group

    for i = #order, GroupRank[group] + 1, -1 do
        if (IsPlayerAceAllowed(self.source, "valex.group." .. order[i])) then return order[i] end
    end

    return group
end

function ValexPlayer:setGroup(group)
    if (not GroupRank[group]) then return false end

    self.group = group

    self:markDirty()
    self:sync("group", self:getGroup())

    if (self.duty and not self:hasGroup("support")) then self:setDuty(false) end

    SendCommandSuggestions(self)
    TriggerEvent("valex_core:GroupChanged", self.source, self:getGroup())

    return true
end

function ValexPlayer:hasGroup(group)
    local rank = GroupRank[group]
    if (not rank) then return false end

    return GroupRank[self:getGroup()] >= rank
end

function ValexPlayer:getMeta(key)
    return self.meta[key]
end

function ValexPlayer:setMeta(key, value)
    if (type(key) ~= "string") then return false end

    self.meta[key] = value
    self.metaChanged = true

    self:markDirty()

    return true
end

function ValexPlayer:getSkin()
    return self.skin
end

function ValexPlayer:setSkin(skin)
    if (skin ~= nil and type(skin) ~= "table") then return false end

    self.skin = skin
    self.skinJson = skin and json.encode(skin) or nil

    self:markDirty()
    self:sync("skin", skin)

    return true
end

function ValexPlayer:getPlaytime()
    return self.stats.playtime + os.time() - self.sessionStart
end

function ValexPlayer:getStats()
    local stats = self.stats

    return {
        kills = stats.kills,
        deaths = stats.deaths,
        headshots = stats.headshots,
        bestStreak = stats.bestStreak,
        playtime = self:getPlaytime(),
        streak = self.streak,
        sessionKills = self.sessionKills,
        sessionDeaths = self.sessionDeaths,
    }
end

function ValexPlayer:resetSession()
    self.streak = 0
    self.sessionKills = 0
    self.sessionDeaths = 0
    self.sessionAssists = 0
    self.sessionDamage = 0
    self.sessionHeadshots = 0
    self.damagedBy = {}
end

function ValexPlayer:resetStats()
    local stats = self.stats

    stats.kills = 0
    stats.deaths = 0
    stats.headshots = 0
    stats.bestStreak = 0

    self:resetSession()
    self:markDirty()
    self:sync("stats", self:getClientStats())
end

function ValexPlayer:isOnDuty()
    return self.duty
end

function ValexPlayer:setDuty(onDuty)
    onDuty = onDuty == true
    if (onDuty and not self:hasGroup("support")) then return false end
    if (onDuty == self.duty) then return true end

    self.duty = onDuty

    self:sync("duty", onDuty)

    TriggerEvent("valex_core:DutyChanged", self.source, onDuty)

    return true
end

function ValexPlayer:setHidden(hidden)
    self.hidden = hidden == true
end

function ValexPlayer:isHidden()
    return self.hidden
end

function ValexPlayer:setGuardExempt(exempt)
    self.gExempt = exempt == true

    if (not self.gExempt) then GuardGrace(self) end
end

function ValexPlayer:setFrozen(frozen)
    self.frozen = frozen == true

    TriggerClientEvent("valex_core:Freeze", self.source, self.frozen)
end

function ValexPlayer:isFrozen()
    return self.frozen
end

function ValexPlayer:getPosition()
    local ped = GetPlayerPed(self.source)
    if (ped == 0) then return end

    local coords = GetEntityCoords(ped)

    return vec4(coords.x, coords.y, coords.z, GetEntityHeading(ped))
end

function ValexPlayer:teleport(coords, bucket, keepReturn)
    local ped = GetPlayerPed(self.source)
    if (ped == 0 or (type(coords) ~= "vector3" and type(coords) ~= "vector4")) then return false end

    local from = self:getPosition()

    if (not keepReturn and from) then self.returnTo = {coords = from, bucket = self.bucket} end
    if (bucket and bucket ~= self.bucket) then self:setBucket(bucket) end

    GuardGrace(self)

    SetEntityCoords(ped, coords.x, coords.y, coords.z, false, false, false, false)

    if (type(coords) == "vector4") then SetEntityHeading(ped, coords.w) end

    return true
end

function ValexPlayer:isDead()
    return self.state == "dead"
end

function ValexPlayer:notify(text, kind, duration)
    Valex.Notify(self.source, text, kind, duration)
end

function ValexPlayer:kick(reason)
    DropPlayer(tostring(self.source), tostring(reason))
end

function Valex.Notify(plyId, text, kind, duration)
    TriggerClientEvent("valex_ui:Notify", plyId, {text = text, kind = kind or "info", duration = duration})
end

function Valex.GetPlayer(plyId)
    return Players[plyId]
end

function Valex.GetPlayers()
    local plyIds = {}

    for plyId in pairs(Players) do
        plyIds[#plyIds + 1] = plyId
    end

    return plyIds
end

function Valex.GetPlayerByLicense(license)
    if (type(license) ~= "string") then return end
    if (license:sub(1, 8) ~= "license:") then license = "license:" .. license end

    return PlayersByLicense[license]
end