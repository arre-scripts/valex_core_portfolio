local weathers = {"EXTRASUNNY", "CLEAR", "CLOUDS", "OVERCAST", "SMOG", "FOGGY", "RAIN", "THUNDER", "CLEARING", "NEUTRAL", "SNOW", "XMAS", "HALLOWEEN"}

World = {hour = Config.World.hour, minute = Config.World.minute, weather = Config.World.weather}

local function getTarget(ctx)
    return ctx.targetId and Players[ctx.targetId]
end

local function getOnline(ctx)
    return Players[ctx.targetId]
end

local function getLabel(ctx)
    if (not ctx.targetId) then return ctx.targetName or ctx.targetLicense or "" end

    return ("%s (%d)"):format(ctx.targetName, ctx.targetId)
end

local function done(key, ...)
    return true, Valex.L(key, ...)
end

local function fail(key, ...)
    return false, Valex.L(key, ...)
end

local function action(id, group, category, fields, handler)
    fields.id = id
    fields.group = group
    fields.category = category
    fields.label = Valex.L("action_" .. id)
    fields.help = Valex.L("help_" .. id)
    fields.handler = handler

    Valex.RegisterAction(fields)
end

local reasonArg = {name = "reason", type = "text", label = Valex.L("argReason"), optional = true}

action("duty", "support", "staff", {command = "duty", duty = false, console = false, args = {{name = "state", type = "choice", options = {"on", "off"}, optional = true}}}, function(ctx)
    local player = Players[ctx.actorId]
    local onDuty = ctx.args.state == nil and not player.duty or ctx.args.state == "on"

    player:setDuty(onDuty)

    return done(onDuty and "dutyOn" or "dutyOff")
end)

action("goto", "staff", "teleport", {command = "goto", target = "player", console = false}, function(ctx)
    local target = getOnline(ctx)
    local coords = target:getPosition()
    if (not coords) then return fail("playerNotFound", ctx.targetId) end

    Players[ctx.actorId]:teleport(vec3(coords.x, coords.y, coords.z + 1.0), target.bucket)

    return done("teleportedTo", getLabel(ctx))
end)

action("bring", "staff", "teleport", {command = "bring", target = "player", console = false}, function(ctx)
    local coords = Players[ctx.actorId]:getPosition()
    if (not coords) then return fail("playerNotFound", ctx.actorId) end

    getOnline(ctx):teleport(vec3(coords.x, coords.y, coords.z + 1.0), Players[ctx.actorId].bucket)

    return done("broughtPlayer", getLabel(ctx))
end)

action("return", "staff", "teleport", {command = "return", target = "player"}, function(ctx)
    local target = getOnline(ctx)
    local back = target.returnTo
    if (not back or not back.coords) then return fail("nothingToReturn", getLabel(ctx)) end

    target:teleport(back.coords, back.bucket, true)

    target.returnTo = nil

    return done("returned", getLabel(ctx))
end)

action("freeze", "staff", "player", {command = "freeze", target = "player", args = {{name = "state", type = "choice", options = {"on", "off"}, optional = true}}}, function(ctx)
    local target = getOnline(ctx)
    local frozen = ctx.args.state == nil and not target.frozen or ctx.args.state == "on"

    target:setFrozen(frozen)

    return done(frozen and "frozen" or "unfrozen", getLabel(ctx))
end)

action("heal", "staff", "player", {command = "heal", target = "self"}, function(ctx)
    if (not getOnline(ctx):heal(200, 100)) then return fail("notAlive", getLabel(ctx)) end

    return done("healed", getLabel(ctx))
end)

action("revive", "staff", "player", {command = "revive", target = "self"}, function(ctx)
    local target = getOnline(ctx)
    local coords = target:getPosition()
    if (not coords) then return fail("playerNotFound", ctx.targetId) end

    target:spawn({coords = coords, loadout = target.loadoutList})

    return done("revived", getLabel(ctx))
end)

action("kill", "admin", "player", {command = "slay", target = "self", confirm = true}, function(ctx)
    if (not getOnline(ctx):kill()) then return fail("notAlive", getLabel(ctx)) end

    return done("killed", getLabel(ctx))
end)

action("kick", "staff", "punish", {command = "kick", target = "player", confirm = true, args = {reasonArg}}, function(ctx)
    local reason = ctx.args.reason or Valex.L("noReason")

    getOnline(ctx):kick(Valex.L("kickedBy", reason))

    TriggerEvent("valex_core:Kicked", {license = ctx.targetLicense, name = ctx.targetName, reason = reason, by = ctx.actorName})

    return done("kicked", getLabel(ctx))
end)

function IsCheatingReason(reason)
    local text = reason:lower()

    for i = 1, #Config.Bans.cheatingWords do
        if (text:find(Config.Bans.cheatingWords[i], 1, true)) then return true end
    end

    return false
end

local function isCheatingBan(ctx, reason)
    if (ctx.via == "anticheat") then return true end
    if (ctx.args.kind) then return ctx.args.kind == "cheating" end

    return IsCheatingReason(reason)
end

action("ban", "admin", "punish", {
    command = "ban",
    target = "account",
    confirm = true,
    limit = {3, 60000},
    args = {
        {name = "duration", type = "duration", label = Valex.L("argDuration")},
        {name = "kind", type = "choice", options = {"cheating", "other"}, label = Valex.L("argBanKind"), optional = true},
        reasonArg,
    },
}, function(ctx)
    local seconds = ParseDuration(ctx.args.duration)
    local reason = ctx.args.reason or Valex.L("noReason")
    local isCheating = isCheatingBan(ctx, reason)
    local target = getTarget(ctx)
    local values = target and GetBanValues(ctx.targetId, ctx.targetLicense) or Database.getKnownValues(ctx.targetLicense)
    local account = target and {id = target.id} or Database.getAccountBrief(ctx.targetLicense)
    local banId = Database.addBan({
        license = ctx.targetLicense,
        name = ctx.targetName or "",
        reason = reason,
        bannedBy = ctx.actorLicense,
        bannedByName = ctx.actorName,
        seconds = seconds or 0,
        values = values,
        cheating = isCheating,
    })

    if (not banId) then return fail("databaseError") end
    if (target) then target:kick(Valex.L("bannedKick", reason)) end

    TriggerEvent("valex_core:Banned", {
        banId = banId,
        license = ctx.targetLicense,
        accountId = account and account.id,
        name = ctx.targetName,
        reason = reason,
        seconds = seconds,
        expiresAt = seconds ~= 0 and os.time() + seconds or nil,
        cheating = isCheating,
        by = ctx.actorName,
        byLicense = ctx.actorLicense,
        via = ctx.via,
    })

    local message = Valex.L("banned", getLabel(ctx), seconds == 0 and Valex.L("permanent") or ctx.args.duration)

    return true, isCheating and message .. " " .. Valex.L("bannedCheating") or message, {banId = banId, cheating = isCheating}
end)

action("unban", "admin", "punish", {
    command = "unban",
    target = "account",
    confirm = true,
    args = {{name = "why", type = "choice", options = {"pardon", "mistake"}, label = Valex.L("argUnbanWhy"), optional = true}},
}, function(ctx)
    local isMistake = ctx.args.why == "mistake"
    local lifted = Database.liftBans(ctx.targetLicense, ctx.actorName, isMistake)
    if (#lifted == 0) then return fail("noBans", getLabel(ctx)) end

    local banIds = {}

    for i = 1, #lifted do
        banIds[i] = lifted[i].id
    end

    TriggerEvent("valex_core:Unbanned", {banIds = banIds, license = ctx.targetLicense, name = ctx.targetName, mistake = isMistake, by = ctx.actorName, byLicense = ctx.actorLicense})

    return done(isMistake and "unbannedMistake" or "unbanned", #lifted, getLabel(ctx))
end)

local function changeGroup(ctx, group)
    local actor = Players[ctx.actorId]
    if (actor and GroupRank[group] >= GroupRank[actor:getGroup()]) then return fail("groupTooHigh", group) end

    local target = getTarget(ctx)

    if (target) then
        target:setGroup(group)

        Database.setAccountGroup(ctx.targetLicense, group)
    elseif (not Database.setAccountGroup(ctx.targetLicense, group)) then
        return fail("accountNotFound", ctx.targetLicense)
    end

    return done("groupSet", getLabel(ctx), group)
end

local staffGroups = {}

for i = 2, #Config.Groups.order do
    staffGroups[#staffGroups + 1] = Config.Groups.order[i]
end

action("setgroup", "manager", "staff", {
    command = "setgroup",
    target = "account",
    confirm = true,
    args = {{name = "group", type = "choice", options = Config.Groups.order, label = Valex.L("argGroup")}},
}, function(ctx)
    return changeGroup(ctx, ctx.args.group)
end)

action("addstaff", "manager", "staff", {
    command = "addstaff",
    target = "account",
    confirm = true,
    args = {{name = "group", type = "choice", options = staffGroups, label = Valex.L("argGroup"), optional = true}},
}, function(ctx)
    return changeGroup(ctx, ctx.args.group or "staff")
end)

action("removestaff", "manager", "staff", {
    command = "removestaff",
    target = "account",
    confirm = true,
}, function(ctx)
    local ok, message = changeGroup(ctx, Config.Groups.default)
    if (not ok) then return ok, message end

    return done("staffRemoved", getLabel(ctx))
end)

action("givemoney", "admin", "player", {command = "givemoney", target = "player", args = {{name = "amount", type = "integer", min = 1, max = 100000000, label = Valex.L("argAmount")}}}, function(ctx)
    if (not getOnline(ctx):addMoney(ctx.args.amount)) then return fail("moneyRefused") end

    return done("moneyGiven", ctx.args.amount, getLabel(ctx))
end)

action("setmoney", "admin", "player", {command = "setmoney", target = "player", confirm = true, args = {{name = "amount", type = "integer", min = 0, max = 100000000, label = Valex.L("argAmount")}}}, function(ctx)
    if (not getOnline(ctx):setMoney(ctx.args.amount)) then return fail("moneyRefused") end

    return done("moneySet", getLabel(ctx), ctx.args.amount)
end)

action("resetstats", "admin", "player", {command = "resetstats", target = "player", confirm = true}, function(ctx)
    getOnline(ctx):resetStats()

    return done("statsReset", getLabel(ctx))
end)

action("announce", "staff", "server", {command = "announce", limit = {2, 10000}, args = {{name = "message", type = "text", label = Valex.L("argMessage")}}}, function(ctx)
    Valex.Notify(-1, ctx.args.message, "info", Config.Admin.announceDuration)

    return done("announced")
end)

action("world", "admin", "server", {
    command = "world",
    args = {
        {name = "hour", type = "integer", min = 0, max = 23, label = Valex.L("argHour")},
        {name = "weather", type = "choice", options = weathers, label = Valex.L("argWeather"), optional = true},
    },
}, function(ctx)
    World.hour = ctx.args.hour
    World.minute = 0
    World.weather = ctx.args.weather or World.weather

    TriggerClientEvent("valex_core:World", -1, World)

    return done("worldSet", World.hour, World.weather)
end)