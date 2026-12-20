local specialKeys = {
    b_100 = "LMB", b_101 = "RMB", b_102 = "MMB", b_115 = "WHEEL UP", b_116 = "WHEEL DOWN",
    b_194 = "UP", b_195 = "DOWN", b_196 = "LEFT", b_197 = "RIGHT",
    b_198 = "DEL", b_199 = "ESC", b_200 = "INS", b_201 = "END", b_210 = "DEL", b_211 = "INS", b_212 = "END",
    b_1000 = "SHIFT", b_1002 = "TAB", b_1003 = "ENTER", b_1004 = "BACKSPACE", b_1008 = "HOME", b_1009 = "PG UP",
    b_1010 = "PG DN", b_1012 = "CAPS", b_1013 = "CTRL", b_1014 = "R CTRL", b_1015 = "ALT", b_1055 = "HOME",
    b_1056 = "PG UP", b_2000 = "SPACE",
}

for i = 0, 11 do
    specialKeys["b_" .. (170 + i)] = "F" .. (i + 1)
end

local keys = {}

function GetBoundKey(command)
    local button = GetControlInstructionalButton(0, joaat(command) | 0x80000000, true)
    if (type(button) ~= "string") then return end
    if (button:sub(1, 2) == "t_") then return button:sub(3):upper() end

    return specialKeys[button]
end

exports("addKey", function(command, text)
    if (type(command) ~= "string" or type(text) ~= "string") then return end

    local resource = GetInvokingResource() or "valex_core"

    for i = 1, #keys do
        if (keys[i].command == command) then
            keys[i] = {command = command, text = text, resource = resource}

            return
        end
    end

    keys[#keys + 1] = {command = command, text = text, resource = resource}
end)

exports("getKeys", function()
    local list = {}

    for i = 1, #keys do
        local entry = keys[i]

        list[i] = {command = entry.command, text = entry.text, key = GetBoundKey(entry.command), resource = entry.resource}
    end

    return list
end)

AddEventHandler("onClientResourceStop", function(resource)
    for i = #keys, 1, -1 do
        if (keys[i].resource == resource) then table.remove(keys, i) end
    end
end)