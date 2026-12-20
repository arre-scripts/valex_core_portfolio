Usernames = {}

local settings = Config.Usernames

local function hasColumn(tableName, column)
    local count = MySQL.scalar.await(
        "SELECT COUNT(*) FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name = ? AND column_name = ?",
        {tableName, column}
    )

    return (count or 0) > 0
end

function Usernames.createTables()
    if (not hasColumn("players", "username_key")) then
        MySQL.query.await("ALTER TABLE players ADD COLUMN username_key VARCHAR(16) NULL DEFAULT NULL, ADD UNIQUE KEY uq_players_username (username_key)")
    end

    if (not hasColumn("players", "name_reset")) then
        MySQL.query.await("ALTER TABLE players ADD COLUMN name_reset TINYINT(1) NOT NULL DEFAULT 0")
    end

    if (not hasColumn("players", "fivem_name")) then
        MySQL.query.await("ALTER TABLE players ADD COLUMN fivem_name VARCHAR(64) NOT NULL DEFAULT ''")
        MySQL.query.await("UPDATE players SET fivem_name = name")
    end

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS player_names (
            id INT UNSIGNED NOT NULL AUTO_INCREMENT,
            player_id INT UNSIGNED NOT NULL,
            name VARCHAR(16) NOT NULL,
            by_name VARCHAR(64) NOT NULL DEFAULT '',
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (id),
            KEY idx_player_names_player (player_id),
            KEY idx_player_names_name (name)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
end

function Usernames.key(name)
    return (name:lower():gsub("[l1]", "i"):gsub("0", "o"))
end

function Usernames.problem(name)
    if (type(name) ~= "string") then return "nameChars" end
    if (#name < settings.min) then return "nameTooShort" end
    if (#name > settings.max) then return "nameTooLong" end
    if (not name:find("^[A-Za-z0-9_]+$")) then return "nameChars" end
    if (not name:find("%a")) then return "nameNoLetter" end

    local word = Words.check(name, true)
    if (word) then return word == "blocked" and "nameBlocked" or "nameReserved" end

    return nil
end

function Usernames.say(problem)
    if (problem == "nameTooShort") then return Valex.L(problem, settings.min) end
    if (problem == "nameTooLong") then return Valex.L(problem, settings.max) end

    return Valex.L(problem)
end

function Usernames.holder(key)
    return MySQL.single.await("SELECT id, name FROM players WHERE username_key = ?", {key})
end

local function buildCandidates(name)
    local candidates, seen = {}, {}

    for attempt = 1, 12 do
        local suffix = attempt <= 6 and tostring(math.random(2, 99)) or ("_" .. math.random(1, 999))
        local candidate = name:sub(1, settings.max - #suffix) .. suffix
        local key = Usernames.key(candidate)

        if (not seen[key] and not Usernames.problem(candidate)) then
            seen[key] = true
            candidates[#candidates + 1] = candidate
        end

        if (#candidates == 6) then break end
    end

    return candidates
end

function Usernames.suggest(name)
    local candidates = buildCandidates(name)
    if (#candidates == 0) then return {} end

    local keys = {}

    for i = 1, #candidates do
        keys[i] = Usernames.key(candidates[i])
    end

    local rows = MySQL.query.await(
        ("SELECT username_key FROM players WHERE username_key IN (%s)"):format(("?, "):rep(#keys):sub(1, -3)),
        keys
    ) or {}
    local taken, suggestions = {}, {}

    for i = 1, #rows do
        taken[rows[i].username_key] = true
    end

    for i = 1, #candidates do
        if (not taken[keys[i]]) then suggestions[#suggestions + 1] = candidates[i] end
        if (#suggestions == 2) then break end
    end

    return suggestions
end

function Usernames.check(account, name)
    local problem = Usernames.problem(name)
    if (problem) then return {status = "invalid", text = Usernames.say(problem)} end

    local holder = Usernames.holder(Usernames.key(name))
    if (not holder) then return {status = "free"} end
    if (holder.id == account.id) then return {status = "current", text = Valex.L("nameIsCurrent")} end

    local text = holder.name:lower() == name:lower() and Valex.L("nameTaken", holder.name) or Valex.L("nameLookAlike", holder.name)

    return {status = "taken", text = text, suggestions = Usernames.suggest(name)}
end

function Usernames.claim(account, name, byName)
    local key = Usernames.key(name)

    MySQL.update.await("UPDATE IGNORE players SET name = ?, username_key = ?, name_reset = 0 WHERE id = ?", {name, key, account.id})

    local holder = Usernames.holder(key)
    if (not holder or holder.id ~= account.id) then return false end

    if (account.hasName and account.name ~= name) then

        MySQL.insert.await("INSERT INTO player_names (player_id, name, by_name) VALUES (?, ?, ?)", {account.id, account.name, byName})
    end

    MySQL.update("UPDATE bans SET name = ? WHERE license = ?", {name, account.license})

    return true
end

function Usernames.saveFivemName(dbId, fivemName)
    MySQL.update("UPDATE players SET fivem_name = ? WHERE id = ?", {fivemName, dbId})
end

function Usernames.requireNew(dbId)
    MySQL.update("UPDATE players SET name_reset = 1 WHERE id = ?", {dbId})
end

function Usernames.findAccount(license)
    local dbRow = MySQL.single.await("SELECT id, license, name, username_key FROM players WHERE license = ?", {license})
    if (not dbRow) then return end

    return {id = dbRow.id, license = dbRow.license, name = dbRow.name, hasName = dbRow.username_key ~= nil}
end

function Usernames.history(dbId)
    return MySQL.query.await(
        "SELECT name, by_name AS byName, UNIX_TIMESTAMP(created_at) AS at FROM player_names WHERE player_id = ? ORDER BY id DESC LIMIT 20",
        {dbId}
    ) or {}
end