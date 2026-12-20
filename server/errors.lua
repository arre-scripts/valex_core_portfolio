if (not Config.Errors.enabled) then return end

local mutedBy = {}

local queue = {}

local lastSent = {}

local reading

local function clean(text)
    return (text:gsub("%^%d", ""):gsub("\27%[[%d;]*m", ""):gsub("%s+$", ""))
end

local function push(text, from)
    if (#queue < 50) then queue[#queue + 1] = {text = text, from = from} end
end

local function finishReading()
    if (not reading) then return end

    push(table.concat(reading.lines, "\n"), "server")

    reading = nil
end

if (RegisterConsoleListener) then
    RegisterConsoleListener(function(channel, message)
        if (type(message) ~= "string") then return end

        for line in message:gmatch("[^\n]+") do
            local text = clean(line)

            if (text:find("SCRIPT ERROR", 1, true)) then
                finishReading()

                reading = {channel = channel, lines = {text}, at = GetGameTimer()}
            elseif (reading and channel == reading.channel and #reading.lines < 12 and text ~= "") then
                reading.lines[#reading.lines + 1] = text
            end
        end
    end)
else
    print("^3[Valex] RegisterConsoleListener is missing; server errors will not reach F8^7")
end

local function wantsErrors(plyId)
    local player = Players[plyId]

    return player ~= nil and not mutedBy[plyId] and player:hasGroup(Config.Errors.group)
end

CreateThread(function()
    while (true) do
        Wait(150)

        if (reading and GetGameTimer() - reading.at > 150) then finishReading() end

        if (#queue > 0) then
            local now = GetGameTimer()
            local sending = queue

            queue = {}

            local targets = {}

            for plyId in pairs(Players) do
                if (wantsErrors(plyId)) then targets[#targets + 1] = plyId end
            end

            local sent = 0

            for i = 1, #sending do
                local entry = sending[i]
                local key = entry.from .. entry.text
                local last = lastSent[key]

                if ((not last or now - last >= Config.Errors.repeatMs) and sent < Config.Errors.perSecond) then
                    lastSent[key] = now
                    sent += 1

                    for t = 1, #targets do
                        TriggerClientEvent("valex_core:ScriptError", targets[t], entry.from, entry.text)
                    end
                end
            end
        end
    end
end)

CreateThread(function()
    while (true) do
        Wait(60000)

        local now = GetGameTimer()

        for key, at in pairs(lastSent) do
            if (now - at > Config.Errors.repeatMs) then lastSent[key] = nil end
        end
    end
end)

Valex.OnNet("valex_core:ClientError", Config.Errors.clientLimit, function(plyId, text)
    if (type(text) ~= "string" or text == "") then return end

    local player = Players[plyId]
    local name = player and player.name or GetPlayerName(plyId) or "?"

    push(clean(text:sub(1, 2000)), ("%s (%d)"):format(name, plyId))
end)

Valex.RegisterAction({
    id = "errors",
    group = Config.Errors.group,
    label = Valex.L("action_errors"),
    help = Valex.L("help_errors"),
    category = "staff",
    command = "errors",
    duty = false,
    console = false,
    args = {{name = "state", type = "choice", options = {"on", "off"}, optional = true}},
    handler = function(ctx)
        local isOn = ctx.args.state == nil and mutedBy[ctx.actorId] == true or ctx.args.state == "on"

        mutedBy[ctx.actorId] = not isOn or nil

        return true, Valex.L(isOn and "errorsOn" or "errorsOff")
    end,
})

AddEventHandler("valex_core:PlayerDropped", function(plyId)
    mutedBy[plyId] = nil
end)
