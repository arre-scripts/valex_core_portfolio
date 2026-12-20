local function readAccount(license)
    local account = Usernames.findAccount(license)
    if (not account) then return nil, Valex.L("accountNotFound", license) end

    return account
end

local function rename(ctx)
    local account, problem = readAccount(ctx.targetLicense)
    if (not account) then return false, problem or "" end

    local result = Naming.give(account, ctx.args.name, ctx.actorName)
    if (result.status ~= "done") then return false, result.text or "" end

    local player = PlayersByLicense[account.license]

    if (player) then player:notify(Valex.L("renamedYou", result.text), "info") end

    return true, Valex.L("renamed", account.name, result.text)
end

local function requireNewName(ctx)
    local account, problem = readAccount(ctx.targetLicense)
    if (not account) then return false, problem or "" end

    local when = Naming.requireNew(account)

    return true, Valex.L(when == "now" and "nameAskedNow" or when == "later" and "nameAskedLater" or "nameAskedJoin", account.name)
end

Valex.RegisterAction({
    id = "rename",
    group = "staff",
    category = "player",
    label = Valex.L("action_rename"),
    help = Valex.L("help_rename"),
    command = "rename",
    target = "account",
    args = {{name = "name", type = "string", max = Config.Usernames.max, label = Valex.L("argUsername")}},
    confirm = true,
    handler = rename,
})

Valex.RegisterAction({
    id = "resetname",
    group = "staff",
    category = "player",
    label = Valex.L("action_resetname"),
    help = Valex.L("help_resetname"),
    command = "resetname",
    target = "account",
    confirm = true,
    handler = requireNewName,
})

exports("setUsername", function(plyId, name, byName)
    local player = Players[plyId]
    if (not player) then return false end

    local result = Naming.give({id = player.id, license = player.license, name = player.name, hasName = true}, name, byName or "")
    if (result.status ~= "done") then return false, result.text end

    return true
end)