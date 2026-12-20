Queue = {}

local waiting = {}

local arriving = {}

local dropped = {}

local lastTicket = 0
local isRunning = false

local classReconnect, classStaff, classEveryone = 0, 1, 100

local function getLimit()
    local limit = Config.Queue.slots > 0 and Config.Queue.slots or GetConvarInt("sv_maxclients", 48)
    if (GetResourceState("valex_admin") ~= "started") then return limit end

    local slots = exports.valex_admin:getSlots()
    if (math.type(slots) == "integer" and slots > 0) then return math.min(limit, slots) end

    return limit
end

local function countArriving(now)
    local count = 0

    for tempId, deadline in pairs(arriving) do
        if (deadline < now or not GetPlayerName(tempId)) then
            arriving[tempId] = nil
        else
            count += 1
        end
    end

    return count
end

local function countFree(now)
    return getLimit() - GetNumPlayerIndices() - countArriving(now)
end

local function admit(plyId, deferrals)
    arriving[plyId] = os.time() + Config.Queue.arriveSeconds

    pcall(deferrals.done)
end

local function getClass(license)
    local droppedAt = dropped[license]

    if (droppedAt and os.time() - droppedAt <= Config.Queue.reconnectSeconds) then
        dropped[license] = nil

        return classReconnect
    end

    local account = Database.getAccountBrief(license)
    if (GetLicenseRank(license, account and account.group_name) >= GroupRank.mod) then return classStaff end
    if (GetResourceState("valex_ranks") ~= "started") then return classEveryone end

    local level = exports.valex_ranks:getQueueLevel(license)

    return classEveryone - (math.tointeger(level) or 0)
end

local function byClass(a, b)
    if (a.class ~= b.class) then return a.class < b.class end

    return a.ticket < b.ticket
end

local function tell(entry, place, total)
    local text = Valex.L("queuePlace", place, total)

    if (entry.class == classStaff) then text = text .. " " .. Valex.L("queueStaff") end
    if (entry.class > classStaff and entry.class < classEveryone) then text = text .. " " .. Valex.L("queueRank") end
    if (text == entry.text) then return end

    entry.text = text

    pcall(entry.deferrals.update, text)
end

local function tick()
    local now = os.time()

    for i = #waiting, 1, -1 do
        local entry = waiting[i]

        if (not entry.goneAt and not GetPlayerName(entry.plyId)) then entry.goneAt = now end
        if (entry.goneAt and now - entry.goneAt > Config.Queue.reconnectSeconds) then table.remove(waiting, i) end
    end

    local free = countFree(now)
    local index = 1

    while (free > 0 and index <= #waiting) do
        local entry = waiting[index]

        if (entry.goneAt) then
            index += 1
        else
            table.remove(waiting, index)
            admit(entry.plyId, entry.deferrals)

            free -= 1
        end
    end

    local total, place = 0, 0

    for i = 1, #waiting do
        if (not waiting[i].goneAt) then total += 1 end
    end

    for i = 1, #waiting do
        local entry = waiting[i]

        if (not entry.goneAt) then
            place += 1

            tell(entry, place, total)
        end
    end
end

local function run()
    if (isRunning) then return end

    isRunning = true

    CreateThread(function()
        while (#waiting > 0) do
            tick()

            Wait(Config.Queue.tickMs)
        end

        isRunning = false
    end)
end

local function findEntry(license)
    for i = 1, #waiting do
        if (waiting[i].license == license) then return waiting[i] end
    end
end

function Queue.enter(plyId, license, deferrals)
    local entry = findEntry(license)
    if (not entry and #waiting == 0 and countFree(os.time()) > 0) then return admit(plyId, deferrals) end

    deferrals.update(Valex.L("queueJoining"))

    local class = getClass(license)

    entry = findEntry(license)

    if (entry) then
        entry.plyId = plyId
        entry.deferrals = deferrals
        entry.class = math.min(class, entry.class)
        entry.goneAt = nil
        entry.text = nil
    else
        lastTicket += 1
        waiting[#waiting + 1] = {license = license, ticket = lastTicket, class = class, plyId = plyId, deferrals = deferrals}
    end

    table.sort(waiting, byClass)

    run()
end

function Queue.left(license)
    local now = os.time()

    for other, droppedAt in pairs(dropped) do
        if (now - droppedAt > Config.Queue.reconnectSeconds) then dropped[other] = nil end
    end

    dropped[license] = now
end

function Queue.getState()
    return {waiting = #waiting, limit = getLimit()}
end