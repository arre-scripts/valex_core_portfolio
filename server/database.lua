local saveQuery = [[
    UPDATE players SET group_name = ?, money = ?, skin = ?, meta = ?, kills = ?, deaths = ?, headshots = ?,
        best_streak = ?, playtime = ?, last_seen = NOW()
    WHERE id = ?
]]

Database = {}

local function addColumn(tableName, column, definition)
    local exists = MySQL.scalar.await(
        "SELECT COUNT(*) FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name = ? AND column_name = ?",
        {tableName, column}
    )
    if (exists and exists > 0) then return end

    MySQL.query.await(("ALTER TABLE %s ADD COLUMN %s %s"):format(tableName, column, definition))
end

function Database.createTables()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS players (
            id INT UNSIGNED NOT NULL AUTO_INCREMENT,
            license VARCHAR(50) NOT NULL,
            name VARCHAR(64) NOT NULL DEFAULT '',
            group_name VARCHAR(32) NOT NULL DEFAULT 'user',
            money INT UNSIGNED NOT NULL DEFAULT 0,
            skin LONGTEXT NULL,
            meta LONGTEXT NULL,
            kills INT UNSIGNED NOT NULL DEFAULT 0,
            deaths INT UNSIGNED NOT NULL DEFAULT 0,
            headshots INT UNSIGNED NOT NULL DEFAULT 0,
            best_streak INT UNSIGNED NOT NULL DEFAULT 0,
            playtime INT UNSIGNED NOT NULL DEFAULT 0,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            last_seen TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (id),
            UNIQUE KEY uq_players_license (license),
            KEY idx_players_kills (kills)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])

    for old, new in pairs(Config.Groups.renamed) do
        MySQL.update.await("UPDATE players SET group_name = ? WHERE group_name = ?", {new, old})
    end

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS bans (
            id INT UNSIGNED NOT NULL AUTO_INCREMENT,
            license VARCHAR(50) NOT NULL,
            name VARCHAR(64) NOT NULL DEFAULT '',
            reason VARCHAR(255) NOT NULL DEFAULT '',
            banned_by VARCHAR(64) NOT NULL DEFAULT '',
            banned_by_name VARCHAR(64) NOT NULL DEFAULT '',
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            expires_at TIMESTAMP NULL DEFAULT NULL,
            lifted_by VARCHAR(64) NULL DEFAULT NULL,
            PRIMARY KEY (id),
            KEY idx_bans_license (license)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])

    addColumn("bans", "name", "VARCHAR(64) NOT NULL DEFAULT ''")
    addColumn("bans", "banned_by_name", "VARCHAR(64) NOT NULL DEFAULT ''")
    addColumn("bans", "lifted_by", "VARCHAR(64) NULL DEFAULT NULL")
    addColumn("bans", "cheating", "TINYINT(1) NOT NULL DEFAULT 0")
    addColumn("bans", "mistake", "TINYINT(1) NOT NULL DEFAULT 0")

    MySQL.query.await("CREATE INDEX IF NOT EXISTS idx_players_headshots ON players (headshots)")
    MySQL.query.await("CREATE INDEX IF NOT EXISTS idx_players_best_streak ON players (best_streak)")

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS ban_identifiers (
            ban_id INT UNSIGNED NOT NULL,
            value VARCHAR(128) NOT NULL,
            PRIMARY KEY (ban_id, value),
            KEY idx_ban_identifiers_value (value)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS player_identifiers (
            player_id INT UNSIGNED NOT NULL,
            value VARCHAR(128) NOT NULL,
            last_seen TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (player_id, value),
            KEY idx_player_identifiers_value (value)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
end

function Database.loadPlayer(license, name)
    local dbRow = MySQL.single.await("SELECT * FROM players WHERE license = ?", {license})
    if (dbRow) then return dbRow end

    local playerId = MySQL.insert.await(
        "INSERT INTO players (license, name, group_name, money) VALUES (?, ?, ?, ?)",
        {license, name, Config.Groups.default, Config.Money.starting}
    )
    if (not playerId) then return end

    return MySQL.single.await("SELECT * FROM players WHERE id = ?", {playerId})
end

local function getSaveParams(player)
    if (player.metaChanged) then
        player.metaJson = next(player.meta) and json.encode(player.meta) or nil
        player.metaChanged = false
    end

    local stats = player.stats

    return {
        player.group, player.money, player.skinJson, player.metaJson, stats.kills, stats.deaths,
        stats.headshots, stats.bestStreak, player:getPlaytime(), player.id,
    }
end

local function markSaved(player)
    player.dirty = false
    player.lastSave = os.time()
end

function Database.savePlayer(player)
    MySQL.update(saveQuery, getSaveParams(player))

    markSaved(player)
end

function Database.saveChanged(everyone)
    local queries = {}
    local oldest = os.time() - Config.Save.maxAge

    for _, player in pairs(Players) do
        if (everyone or player.dirty or player.lastSave <= oldest) then
            queries[#queries + 1] = {query = saveQuery, values = getSaveParams(player)}

            markSaved(player)
        end
    end

    if (#queries == 0) then return 0 end

    MySQL.transaction(queries)

    return #queries
end

local function placeholders(count)
    return ("?, "):rep(count):sub(1, -3)
end

function Database.saveIdentifiers(playerId, values)
    if (#values == 0) then return end

    local params = {}

    for i = 1, #values do
        params[#params + 1] = playerId
        params[#params + 1] = values[i]
    end

    MySQL.query(
        ("INSERT INTO player_identifiers (player_id, value) VALUES %s ON DUPLICATE KEY UPDATE last_seen = NOW()"):format(("(?, ?), "):rep(#values):sub(1, -3)),
        params
    )
end

function Database.findBan(values)
    local list = placeholders(#values)
    local params = {}

    for i = 1, #values do
        params[i] = values[i]
        params[#values + i] = values[i]
    end

    return MySQL.single.await(([[
        SELECT id, license, reason, UNIX_TIMESTAMP(expires_at) AS expires_at FROM bans
        WHERE (expires_at IS NULL OR expires_at > NOW())
            AND (license IN (%s) OR id IN (SELECT ban_id FROM ban_identifiers WHERE value IN (%s)))
        ORDER BY expires_at IS NULL DESC, expires_at DESC LIMIT 1
    ]]):format(list, list), params)
end

function Database.addBanValues(banId, values)
    if (#values == 0) then return end

    local params = {}

    for i = 1, #values do
        params[#params + 1] = banId
        params[#params + 1] = values[i]
    end

    MySQL.query(("INSERT IGNORE INTO ban_identifiers (ban_id, value) VALUES %s"):format(("(?, ?), "):rep(#values):sub(1, -3)), params)
end

function Database.getKnownValues(license)
    local rows = MySQL.query.await([[
        SELECT pi.value FROM player_identifiers pi JOIN players p ON p.id = pi.player_id WHERE p.license = ?
    ]], {license}) or {}
    local values = {}

    for i = 1, #rows do
        values[i] = rows[i].value
    end

    return values
end

function Database.addBan(ban)
    local banId = MySQL.insert.await(
        "INSERT INTO bans (license, name, reason, banned_by, banned_by_name, cheating, expires_at) VALUES (?, ?, ?, ?, ?, ?, IF(? > 0, NOW() + INTERVAL ? SECOND, NULL))",
        {ban.license, ban.name, ban.reason, ban.bannedBy, ban.bannedByName, ban.cheating and 1 or 0, ban.seconds, ban.seconds}
    )

    if (banId) then Database.addBanValues(banId, ban.values) end

    return banId
end

function Database.liftBans(license, liftedBy, isMistake)
    local lifted = MySQL.query.await(
        "SELECT id, cheating FROM bans WHERE license = ? AND (expires_at IS NULL OR expires_at > NOW())",
        {license}
    ) or {}
    if (#lifted == 0) then return lifted end

    local ids = {}

    for i = 1, #lifted do
        ids[i] = lifted[i].id
    end

    MySQL.update.await(
        ("UPDATE bans SET expires_at = NOW(), lifted_by = ?, mistake = ? WHERE id IN (%s)"):format(("?, "):rep(#ids):sub(1, -3)),
        {liftedBy, isMistake and 1 or 0, table.unpack(ids)}
    )

    return lifted
end

function Database.liftBan(banId, liftedBy)
    return MySQL.update.await(
        "UPDATE bans SET expires_at = NOW(), lifted_by = ? WHERE id = ? AND (expires_at IS NULL OR expires_at > NOW())",
        {liftedBy, banId}
    ) or 0
end

function Database.getBan(banId)
    return MySQL.single.await("SELECT id, license, name FROM bans WHERE id = ?", {banId})
end

function Database.getCheatingBans(since, banIds)
    local idList = #banIds > 0 and ("?, "):rep(#banIds):sub(1, -3) or "NULL"

    return MySQL.query.await(([[
        SELECT b.id, b.license, b.name, b.reason, b.banned_by_name AS bannedBy, b.mistake = 1 AS mistake,
            UNIX_TIMESTAMP(b.created_at) AS createdAt, UNIX_TIMESTAMP(b.expires_at) AS expiresAt, p.id AS accountId
        FROM bans b LEFT JOIN players p ON p.license = b.license
        WHERE b.cheating = 1 AND (b.created_at >= FROM_UNIXTIME(?) OR b.id IN (%s))
        ORDER BY b.id
    ]]):format(idList), {since, table.unpack(banIds)}) or {}
end

function Database.getBans(filter)
    local where, params = {"1 = 1"}, {}

    if (filter.license) then
        where[#where + 1] = "license = ?"
        params[#params + 1] = filter.license
    end

    if (filter.text) then
        local like = "%" .. filter.text:gsub("[%%_\\]", "\\%0") .. "%"

        where[#where + 1] = "(name LIKE ? OR license LIKE ? OR reason LIKE ?)"
        params[#params + 1] = like
        params[#params + 1] = like
        params[#params + 1] = like
    end

    if (filter.active) then where[#where + 1] = "(expires_at IS NULL OR expires_at > NOW())" end

    params[#params + 1] = filter.offset or 0

    return MySQL.query.await(([[
        SELECT id, license, name, reason, banned_by_name AS bannedBy, UNIX_TIMESTAMP(created_at) AS createdAt,
            UNIX_TIMESTAMP(expires_at) AS expiresAt, lifted_by AS liftedBy, cheating, mistake,
            (expires_at IS NULL OR expires_at > NOW()) AS active
        FROM bans WHERE %s ORDER BY id DESC LIMIT 50 OFFSET ?
    ]]):format(table.concat(where, " AND ")), params) or {}
end

function Database.getAccountBrief(license)
    return MySQL.single.await("SELECT id, name, group_name FROM players WHERE license = ?", {license})
end

function Database.getAccount(license)
    return MySQL.single.await([[
        SELECT id, license, name, fivem_name AS fivemName, group_name AS `group`, money, skin, kills, deaths, headshots,
            best_streak AS bestStreak, playtime, UNIX_TIMESTAMP(created_at) AS createdAt, UNIX_TIMESTAMP(last_seen) AS lastSeen
        FROM players WHERE license = ?
    ]], {license})
end

function Database.findAccounts(text)
    local like = "%" .. text:gsub("[%%_\\]", "\\%0") .. "%"

    return MySQL.query.await([[
        SELECT license, name, fivem_name AS fivemName, group_name AS `group`, UNIX_TIMESTAMP(last_seen) AS lastSeen
        FROM players
        WHERE name LIKE ? OR fivem_name LIKE ? OR license LIKE ? OR id IN (SELECT player_id FROM player_names WHERE name LIKE ?)
        ORDER BY last_seen DESC LIMIT 20
    ]], {like, like, "license:" .. text:gsub("^license:", "") .. "%", like}) or {}
end

function Database.getStaffAccounts()
    return MySQL.query.await([[
        SELECT license, name, group_name AS `group`, UNIX_TIMESTAMP(last_seen) AS lastSeen, playtime FROM players
        WHERE group_name <> 'user' ORDER BY name
    ]]) or {}
end

function Database.setAccountGroup(license, group)
    return (MySQL.update.await("UPDATE players SET group_name = ? WHERE license = ?", {group, license}) or 0) > 0
end

function Database.getLeaderboard()
    return MySQL.query.await(
        "SELECT name, kills, deaths, headshots, best_streak AS bestStreak FROM players WHERE username_key IS NOT NULL ORDER BY kills DESC LIMIT 20"
    ) or {}
end

CreateThread(function()
    local intervalMs = Config.Save.interval * 1000

    while (true) do
        Wait(intervalMs)

        Database.saveChanged(false)
    end
end)