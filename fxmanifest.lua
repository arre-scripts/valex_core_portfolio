fx_version "cerulean"
game "gta5"
lua54 "yes"
use_experimental_fxv2_oal "yes"

name "valex_core"
author "Arre"
version "0.1.0"
description "Valex framework: players, database, callbacks, commands, spawning, combat and security"

dependency "oxmysql"

shared_scripts {
    "shared/config.lua",
    "shared/weapons.lua",
    "shared/main.lua",
    "locales/en.lua",
}

server_scripts {
    "@oxmysql/lib/MySQL.lua",
    "shared/words.lua",
    "server/players.lua",
    "server/guard.lua",
    "server/database.lua",
    "server/network.lua",
    "server/commands.lua",
    "server/buckets.lua",
    "server/spawn.lua",
    "server/loadout.lua",
    "server/headshots.lua",
    "server/combat.lua",
    "server/carried.lua",
    "server/security.lua",
    "server/queue.lua",
    "server/usernames.lua",
    "server/naming.lua",
    "server/join.lua",
    "server/actions.lua",
    "server/admin.lua",
    "server/names_admin.lua",
    "server/errors.lua",
    "server/exports.lua",
}

client_scripts {
    "client/main.lua",
    "client/world.lua",
    "client/spawn.lua",
    "client/loadout.lua",
    "client/restore.lua",
    "client/keys.lua",
    "client/errors.lua",
}

files {
    "imports.lua",
}