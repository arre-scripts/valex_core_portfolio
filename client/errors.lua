if (not Config.Errors.enabled) then return end

RegisterNetEvent("valex_core:ScriptError", function(from, text)
    if (type(text) ~= "string") then return end

    local shown = text:gsub("SCRIPT ERROR:?%s*", "")

    print(("^1[Valex] error^7 ^3(%s)^7\n%s"):format(tostring(from), shown))
end)

if (not RegisterConsoleListener) then return end

local reading

RegisterConsoleListener(function(channel, message)
    if (type(message) ~= "string" or message:find("[Valex] error", 1, true)) then return end

    for line in message:gmatch("[^\n]+") do
        local text = line:gsub("%^%d", ""):gsub("%s+$", "")

        if (text:find("SCRIPT ERROR", 1, true)) then
            reading = {lines = {text}, at = GetGameTimer()}

            SetTimeout(200, function()
                local done = reading

                reading = nil

                if (done) then TriggerServerEvent("valex_core:ClientError", table.concat(done.lines, "\n")) end
            end)
        elseif (reading and #reading.lines < 12 and text ~= "") then
            reading.lines[#reading.lines + 1] = text
        end
    end
end)
