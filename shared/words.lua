Words = {}

Words.blocked = {
    "nigger", "nigga", "faggot", "fag", "retard", "kike", "spic", "chink", "tranny",
    "hitler", "nazi", "kkk", "isis", "rape", "cunt", "whore", "slut",
}

Words.allowed = {"grape", "drape", "scrape", "therapist", "spice", "spicy", "crisis", "scunthorpe"}

Words.reserved = {
    "admin", "staff", "owner", "moderator", "valex", "console", "system", "support", "official", "developer",
}

Words.reservedWhole = {
    "mod", "mods", "dev", "gm", "root", "server", "player", "unknown", "null", "nil", "anonymous",
}

local folds = {
    ["0"] = "o", ["1"] = "i", ["l"] = "i", ["|"] = "i", ["!"] = "i", ["3"] = "e", ["4"] = "a", ["@"] = "a",
    ["5"] = "s", ["$"] = "s", ["7"] = "t", ["8"] = "b", ["9"] = "g",
}

function Words.fold(text)
    return (text:lower():gsub("[01l|!34@5$789]", folds):gsub("[^a-z]", ""))
end

local function foldList(list)
    local folded = {}

    for i = 1, #list do
        folded[i] = Words.fold(list[i])
    end

    return folded
end

local blockedFolded = foldList(Words.blocked)
local allowedFolded = foldList(Words.allowed)
local reservedFolded = foldList(Words.reserved)

local wholeFolded = {}

for i = 1, #Words.reservedWhole do
    wholeFolded[Words.fold(Words.reservedWhole[i])] = true
end

local function containsAny(plain, list)
    for i = 1, #list do
        if (plain:find(list[i], 1, true)) then return true end
    end

    return false
end

function Words.check(text, isWholeChecked)
    local plain = Words.fold(text)
    local unblocked = plain

    for i = 1, #allowedFolded do
        unblocked = unblocked:gsub(allowedFolded[i], "")
    end

    if (containsAny(unblocked, blockedFolded)) then return "blocked" end
    if (containsAny(plain, reservedFolded)) then return "reserved" end
    if (isWholeChecked and wholeFolded[plain]) then return "reserved" end

    return nil
end