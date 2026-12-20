Valex = {}

GroupRank = {}

for i = 1, #Config.Groups.order do
    GroupRank[Config.Groups.order[i]] = i
end

function Valex.L(key, ...)
    local text = Locale and Locale[key]
    if (not text) then return key end
    if (select("#", ...) == 0) then return text end

    return text:format(...)
end