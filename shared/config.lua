Config = {}

Config.Groups = {

    order = {"user", "support", "staff", "admin", "manager", "owner"},

    renamed = {mod = "staff"},

    default = "user",

    tags = {
        support = {label = "SUPPORT", color = "#2ecc71"},
        staff = {label = "STAFF", color = "#33bacc"},
        admin = {label = "ADMIN", color = "#0e95a7"},
        manager = {label = "MANAGER", color = "#116975"},
        owner = {label = "OWNER", color = "#0e7381"},
    },
}

Config.Money = {

    starting = 0,
}

Config.Save = {

    interval = 60,

    maxAge = 600,
}

Config.Spawn = {
    coords = vec4(-1037.74, -2737.86, 20.17, 329.0),
    bucket = 0,
    loadout = {},
    armour = 0,
    protection = 0,
}

Config.Respawn = {

    delay = 5000,

    killCreditWindow = 10000,
}

Config.DefaultModel = "mp_m_freemode_01"

Config.World = {

    hour = 13,
    minute = 0,
    weather = "EXTRASUNNY",

    infiniteStamina = true,
}

Config.Client = {

    pollInterval = 250,
}

Config.RateLimits = {
    default = {10, 1000},
    join = {2, 10000},
    spawnDone = {5, 1000},
    death = {3, 2000},
    protection = {3, 1000},
    scoreboard = {4, 1000},
    leaderboard = {2, 1000},

    action = {4, 2000},
    commands = {2, 2000},
}

Config.Queue = {

    slots = 0,

    reconnectSeconds = 120,

    arriveSeconds = 120,

    tickMs = 1000,
}

Config.LeaderboardCache = 60

Config.Admin = {

    dutyOnJoin = false,

    announceDuration = 10000,
}

Config.Bans = {

    identifiers = {"license", "license2", "fivem", "discord", "steam", "xbl", "live"},

    tokens = true,

    cheatingWords = {"cheat", "aimbot", "hack", "mod menu", "modmenu", "injector", "triggerbot", "silent aim"},
}

Config.Guard = {

    tickMs = 1000,

    moveGrace = 4000,

    maxSpeed = 14.0,
    speedTicks = 3,

    teleportDistance = 60.0,

    stateTicks = 3,

    noDamageAmount = 150,
    noDamageWindow = 2000,

    range = {melee = 10.0, pistol = 250.0, smg = 250.0, shotgun = 150.0, rifle = 600.0, mg = 600.0, sniper = 2500.0},

    gun = {damage = 30, fireRate = 600},

    headshotFactor = 3.0,

    fireRateSlack = 4,

    melee = {damage = 400, hits = 6},

    offCameraAngle = 60.0,

    statHits = 60,

    headshotShare = 0.65,

    aimOffset = 1.0,

    offCameraShare = 0.15,

    spamCount = 40,
    spamWindow = 10000,

    explosionCount = 5,
    explosionWindow = 10000,

    queueSize = 256,
}

Config.Usernames = {

    min = 3,
    max = 16,

    bucket = 4000,

    checkLimit = {6, 2000},
    chooseLimit = {3, 3000},

    changeDays = 30,
}

Config.Errors = {

    enabled = true,

    group = "staff",

    perSecond = 10,
    repeatMs = 10000,

    clientLimit = {10, 10000},
}
