-- ABS_Panel.lua  (v11.9: Discord webhook tab (Secret and Secret Shiny alerts with your name and avatar, editable messages, test buttons) and lighter theme chips; v11.8: tabs, Quick switches and sections are ordered by relevance; black and white accent colours, one-tap accent swatches, theme chips show their own base colour; v11.7: the hub is reorganised into grouped tabs (Automation, Fighters, Game, Hub) and Settings is split into Appearance, Tweaks and Profiles; v11.6: new colours (Snow, Onyx, Crimson, Sunset, Graphite), a glass look (see-through panels, light edge, soft sheen), roundness, window size and a custom accent colour, all saved; v11.5: Settings are saved per Roblox account (UserId), with named profiles, an Auto-save switch, Revert, Reset defaults, settings codes and copy-from-account; v11.4: Performance mode with three graphics presets (Medium, Low, Potato) and an adjustable Walk Speed, both in Settings; v11.3: Auto Click, damage-per-click requests (Action "DPC") with a delay of 1 to 50 ms and the HUD button pressing like a real click; v11.2: Anti AFK; the Quick switches are saved when you toggle them and switched back on when you execute; v11.1: Auto Trial joins the Trial Chamber when it opens, remembers world and spot, leaves at a room limit and puts you back so Farm and Star resume; v11: premium hub UI, theme presets, background/banner images from links; v10.4: Auto Star no longer switches itself off when yen runs out; v10.3: Auto Equip Best added; v10.2: Auto Trial added (kills trial mobs, presses TrialButton, walks into the exit portal); v10.1: Fuse materials per call up to 100, default 100; v10: v9 + GUI writes moved off worker threads; this was the real cause of the "Plugin capability" error and the stalled farm)
-- Anime Brawlers Simulator, PlaceId 117337409758030
-- Built from Place_117337409758030.rbxlx (client scripts + ReplicatedStorage only).
-- Layout: left sidebar tabs (Farm / Star / Fuse / Settings), main options, right Quick panel
-- with the three master switches. RightShift shows or hides the window.
-- Coordinates: Roblox world space, Y-up, studs.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local LocalPlayer = Players.LocalPlayer

----------------------------------------------------------------------
-- CONFIG (the panel edits the fields marked "panel" at runtime)
----------------------------------------------------------------------
local Config = {
    PlaceId = 117337409758030, -- source: your link and the .rbxlx filename
    PanelHotkey = Enum.KeyCode.RightShift,

    Remotes = {
        -- source: GameClient.lua lines 19-23
        Folder = "GameRemotes",
        Action = "Action",              -- RemoteEvent: FireServer(actionName, ...)
        GetSnapshot = "GetSnapshot",    -- RemoteFunction: InvokeServer() -> snapshot table
        ActionResult = "ActionResult",  -- RemoteEvent: (success, message, data, actionName)
        DamageResult = "DamageResult",  -- RemoteEvent: (damage, _, _, kind, target, ...), GameClient.lua ~3532; kind "CLICK" = an accepted click
    },

    Farm = {
        -- source: GameClient.lua ~7971-7985 (Workspace.LiveNPCs, Models with attribute IsGameNPC)
        NpcFolderName = "LiveNPCs",
        -- source: GameClient.lua ~8150: fighters live in Workspace.PlayerFighters.<UserId>,
        -- each with IsPlayerFighter, OwnerUserId and an ObjectValue child "AssignedTarget"
        FightersFolderName = "PlayerFighters",
        FallbackRange = 112.5,           -- source: GameConfig.Game.NPCTargetRange (fallback only)
        MobName = nil,                   -- panel: nil = any mob, otherwise the Model.Name to farm
        Teleport = true,                 -- panel
        StandOffset = Vector3.new(0, 0, 6), -- UNCALIBRATED
        Interval = 0.2,                  -- UNCALIBRATED, seconds between farm steps
        FireGap = 0.35,                  -- panel, UNCALIBRATED: seconds between AttackTarget sends while fighters are unassigned
        Refire = 3,                      -- UNCALIBRATED: slow resend gap when fighters stay unassigned or the fighter folder is missing
        MaxFastFires = 8,                -- UNCALIBRATED: fast sends before falling back to Refire
        PostKillDelay = 1.0,             -- UNCALIBRATED: settle time after a kill (a manual off/on works, so the server seems to need a moment)
        HitCheck = true,                 -- panel: verify that the target's Health actually drops
        HitTimeout = 4,                  -- panel, UNCALIBRATED: seconds without a Health drop before a recovery step
        SkipSeconds = 20,                -- UNCALIBRATED: how long a mob that never took damage is skipped
        RetreatAfterKill = true,         -- UNCALIBRATED: send Retreat after a kill; set false to test whether Retreat is what stalls the farm
        WatchdogSeconds = 12,            -- UNCALIBRATED: no kill and no Health drop for this long = automatic restart (same effect as toggling off/on); must be above the ~8 s respawn
        UnreadableSeconds = 30,          -- UNCALIBRATED: how long an object that raised an error is ignored before it is tried again
        CycleMode = true,                -- panel: every CycleSeconds the farm state is wiped (same as toggling off/on) and AttackTarget is spammed every FireGap seconds
        CycleSeconds = 1.5,              -- panel, UNCALIBRATED: gap between automatic off/on cycles
        TeleportRetries = 3,             -- UNCALIBRATED: teleports toward one mob before it is skipped as unreachable
        Log = true,                      -- prints farm events to the console (target, kill, recovery, skip)
        -- source: GameConfig.Game.NPCRespawnSeconds = 8 (mobs come back on their own)
    },

    Trial = {
        -- sources: TrialClient (ActiveTrialId, TrialRoom, InTrialLobby), CombatTargetRange.Compatible (mob TrialId,
        -- TrialRoomActive), TrialGeometryReadyClient (TrialButton), IslandPortals (TrialButtonExitPortal)
        KillMobs = true,                 -- panel
        PressButton = true,              -- panel
        UsePortal = true,                -- panel
        Interval = 0.25,                 -- UNCALIBRATED, seconds between trial steps
        PostKillDelay = 0.4,             -- UNCALIBRATED, settle time after a kill (Auto Farm uses Farm.PostKillDelay)
        ClearSettle = 0.75,              -- UNCALIBRATED, seconds with no live mob before the portal/button step (waves)
        ButtonGap = 1.5,                 -- panel, UNCALIBRATED, seconds between button presses
        ButtonStandOffset = Vector3.new(0, 3, 0), -- UNCALIBRATED, where to stand relative to the button part
        PortalGap = 1.0,                 -- UNCALIBRATED, seconds between moves into the exit portal
        PortalStandOffset = Vector3.new(0, 3, 0), -- UNCALIBRATED, IslandPortals.OpenDistance is 9 studs
        -- Trial session: join when it opens, leave at a room limit, go back to where you were farming.
        -- sources: TrialConfig (WarningSeconds 60, LobbyGraceSeconds 60, MaxRoom 100, PortalDistance 13), TrialState
        -- attributes NextAt / LastStartedAt (TrialClient), TrialAction "MenuEnter" / "Enter" / "Return" (teleport menu
        -- and TrialClient), Action "Travel" <world id> (teleport menu). Whether the server accepts each of them at a
        -- given moment is not in the client dump.
        AutoJoin = true,                 -- panel: enter the Trial Chamber by itself when the game opens it
        JoinLeadSeconds = 20,            -- panel, UNCALIBRATED: start trying this many seconds before NextAt (max useful = TrialConfig.WarningSeconds)
        EnterGap = 3,                    -- UNCALIBRATED, seconds between enter attempts
        PortalFallback = true,           -- after 2 MenuEnter tries without effect: stand at the Namei portal and send "Enter" like the game's own prompt
        RoomLimit = 0,                   -- panel: leave once this room is cleared; 0 = no limit (TrialConfig.MaxRoom is 100)
        AutoReturn = true,               -- panel: press RETURN by itself once the result screen is up
        ReturnDelay = 1.5,               -- UNCALIBRATED, seconds between the result and the first Return
        ReturnGap = 2,                   -- UNCALIBRATED, seconds between Return sends
        ReturnHome = true,               -- panel: travel back to the world and spot you had before the trial
        RestoreSettle = 1.5,             -- UNCALIBRATED, seconds to let the server finish its own teleport before moving you
        GoneDebounce = 2.5,              -- UNCALIBRATED, seconds without any trial attribute before the run counts as over
        TravelGap = 2.5,                 -- UNCALIBRATED, seconds between Travel sends
        TravelTries = 6,                 -- UNCALIBRATED
        HomeTolerance = 8,               -- studs: closer than this to the saved spot counts as "back"
        Log = true,                      -- prints trial events to the console
    },

    Click = {
        -- sources: GameClient.lua ~490 and ~4258 (Action:FireServer("DPC")); GameClient.lua ~297 (button press animation)
        DelayMs = 5,                     -- panel: milliseconds between two clicks (slider 1 to 50; 5 ms = 200 clicks per second)
        CapAtGameLimit = false,          -- panel: on = never above GameConfig.Game.DPCMaxClicksPerSecond (6 in this dump)
        ShowPress = true,                -- panel: pulse the HUD's round DPC button like a real press
        PulseGap = 0.16,                 -- UNCALIBRATED: seconds between button pulses (one pulse takes about 0.23 s)
        BurstSeconds = 0.1,              -- UNCALIBRATED: after a late frame, at most this many seconds of clicks go out at once
    },

    Webhook = {
        -- Not in PERSISTED on purpose: the URL is a secret, so it is saved only in this account's own file (Profiles.serialize)
        -- and never ends up in settings codes, named profiles or "Copy its settings".
        Enabled = false,                 -- panel: master switch
        Url = "",                        -- panel: https://discord.com/api/webhooks/<id>/<token>
        NotifySecret = true,             -- panel: alert for a Secret fighter
        NotifyShiny = true,              -- panel: alert for a Secret Shiny fighter
        SecretMessage = "{display} (@{user}) just hatched a Secret: {fighter}!",
        ShinyMessage = "{display} (@{user}) just hatched a SHINY Secret: {fighter}!!",
        MinGap = 1.0,                    -- UNCALIBRATED: seconds between two posts (Discord answers 429 when a webhook is hit too fast)
        MaxRetries = 2,                  -- UNCALIBRATED: resends after an HTTP 429
    },

    Equip = {
        -- sources: GameClient.lua ~3178 (Action:FireServer("Equip", uid) toggles one fighter); snapshot fields
        -- Inventory[].UID/Rarity/Level/Equipped and EquipCapacity; GameConfig.Game.StartingEquipSlots = 3 (fallback)
        Interval = 2,                    -- panel, UNCALIBRATED, seconds between checks
        SendGap = 0.2,                   -- UNCALIBRATED, seconds between two toggles inside one step
        MaxToggles = 12,                 -- UNCALIBRATED, toggles sent per step at most
        TieByLevel = true,               -- panel: same rarity, the higher Level is equipped first
        StuckSteps = 2,                  -- UNCALIBRATED: the same planned change repeated this often stops the feature
    },

    Fuse = {
        -- source: GameClient.lua ~4457 Action:FireServer("Fuse", targetUID, {materialUID, ...})
        -- client rules ~4360-4455: target level < MaxFighterLevel; materials not Locked/Starter/Equipped
        Interval = 2,                    -- UNCALIBRATED
        MaxMaterialsPerCall = 100,       -- panel (1-1000), UNCALIBRATED: the server limit is not in the dump
        MaterialMaxRarity = "Common",    -- panel
        SkipShiny = true,                -- panel
        TargetUid = nil,                 -- panel: nil = auto (best equipped fighter below max level)
    },

    Hatch = {
        -- source: GameClient.lua ~5411 Action:FireServer("Gacha", worldIndex, gachaId)
        World = nil,                     -- panel: nil = current world
        GachaId = nil,                   -- panel: nil = first star of the chosen world
        Interval = 0.5,                  -- panel, UNCALIBRATED
        ResultTimeout = 6,               -- UNCALIBRATED
        MoveToStar = true,               -- panel: stand next to the star (the game only opens it within StarOpenDistance)
        StandMargin = 6,                 -- UNCALIBRATED: stay this many studs inside GameConfig.Game.StarOpenDistance (18)
        StandOffset = Vector3.new(0, 3, 6), -- UNCALIBRATED: where to stand relative to the star part
        NoYenRetry = 2,                  -- UNCALIBRATED: seconds to wait after an InsufficientYen answer before trying again (Auto Star stays on)
        ArriveDelay = 0.4,               -- UNCALIBRATED: wait after moving so the game's proximity check (runs every 0.1 s) sees you
    },
    Performance = {
        -- Graphics presets for weak PCs and AFK farming. "Off" writes every changed value back.
        Mode = "Off",                    -- panel: Off | Medium | Low | Potato
        BatchSize = 600,                 -- UNCALIBRATED: objects processed per frame during a sweep (lower = smoother but slower)
        MaxObjects = 500000,             -- safety bound: most Workspace and Lighting objects one sweep will touch
    },

    Move = {
        Enabled = false,                 -- panel: hold WalkSpeed at the value below
        WalkSpeed = 50,                  -- panel, UNCALIBRATED: studs per second (the Roblox default is 16)
    },
}

----------------------------------------------------------------------
-- Single-instance guard
----------------------------------------------------------------------
local env = (getgenv and getgenv()) or _G
if env.ABS_Instance then
    pcall(env.ABS_Instance.Stop)
    env.ABS_Instance = nil
end

local Runner = {
    Running = {}, Connections = {}, Stopped = false,
    Gen = {},                -- [feature] = current loop generation; an older loop exits when it resumes
    StepStart = {},          -- [feature] = os.clock() when the running step began (nil between steps)
    SkipGameModules = false, -- set automatically if a step hangs, so the game's CombatTargetRange calls are bypassed
}

local function note(message)
    print("[ABS] " .. message)
end

if game.PlaceId ~= Config.PlaceId then
    warn(("[ABS] PlaceId is %d, the dump is from %d. Continuing; features gate themselves on what resolves."):format(game.PlaceId, Config.PlaceId))
end

----------------------------------------------------------------------
-- Remotes and the game's own modules
----------------------------------------------------------------------
local gameRemotes = ReplicatedStorage:WaitForChild(Config.Remotes.Folder, 10)
local Action = gameRemotes and gameRemotes:WaitForChild(Config.Remotes.Action, 10)
local GetSnapshot = gameRemotes and gameRemotes:WaitForChild(Config.Remotes.GetSnapshot, 10)
local ActionResult = gameRemotes and gameRemotes:WaitForChild(Config.Remotes.ActionResult, 10)

if not (Action and Action:IsA("RemoteEvent")
    and GetSnapshot and GetSnapshot:IsA("RemoteFunction")
    and ActionResult and ActionResult:IsA("RemoteEvent")) then
    warn("[ABS] ReplicatedStorage.GameRemotes.{Action,GetSnapshot,ActionResult} not found with the expected classes. Not starting.")
    return
end

local function safeRequire(moduleName)
    local module = ReplicatedStorage:FindFirstChild(moduleName)
    if not module then
        return nil
    end
    local ok, result = pcall(require, module)
    return ok and result or nil
end

local GameConfig = safeRequire("GameConfig")
local CombatTargetRange = safeRequire("CombatTargetRange")
local StarOpenFeedback = safeRequire("StarOpenFeedback")

local function gameSetting(key, default)
    local gameTable = GameConfig and GameConfig.Game
    local value = gameTable and tonumber(gameTable[key])
    return value or default
end

----------------------------------------------------------------------
-- Pure helpers
----------------------------------------------------------------------
local DEFAULT_RARITY_ORDER = { "Common", "Rare", "Epic", "Legendary", "Mythical", "Secret" } -- GameConfig.RarityOrder

local RarityOrder = (GameConfig and type(GameConfig.RarityOrder) == "table" and GameConfig.RarityOrder) or DEFAULT_RARITY_ORDER
local RarityRank = {}
for index, name in ipairs(RarityOrder) do
    RarityRank[name] = index
end

local function rarityRankOf(name)
    return RarityRank[name] or 0
end

local function isFiniteVector3(v)
    return math.abs(v.X) < 1e6 and math.abs(v.Y) < 1e6 and math.abs(v.Z) < 1e6
end

local function getRoot()
    local character = LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if root and root:IsA("BasePart") then
        return root
    end
    return nil
end

local function npcRoot(npc)
    local part = npc.PrimaryPart or npc:FindFirstChild("HumanoidRootPart")
    if part and part:IsA("BasePart") and isFiniteVector3(part.Position) then
        return part
    end
    return nil
end

local function currentWorld()
    return LocalPlayer:GetAttribute("CurrentWorld") or 1
end

-- Mirrors validPointerTarget in GameClient.lua (~4187), minus the range check.
local function validNpc(npc)
    if npc:GetAttribute("RaidInvulnerable") == true then
        return false
    end
    if not (npc:IsA("Model") and npc:GetAttribute("IsGameNPC")) then
        return false
    end
    if (tonumber(npc:GetAttribute("Health")) or 0) <= 0 then
        return false
    end
    if npc:GetAttribute("Defeated") then
        return false
    end
    if (npc:GetAttribute("WorldIndex") or 1) ~= currentWorld() then
        return false
    end
    return true
end

local function inSelectRange(npc, rootPart)
    if CombatTargetRange and type(CombatTargetRange.CanSelect) == "function" and not Runner.SkipGameModules then
        local ok, result = pcall(CombatTargetRange.CanSelect, LocalPlayer, npc)
        if ok then
            return result == true
        end
    end
    local part = npcRoot(npc)
    return part ~= nil and (part.Position - rootPart.Position).Magnitude <= Config.Farm.FallbackRange
end

local function uiBusy()
    return LocalPlayer:GetAttribute("InitialLoading") == true
        or LocalPlayer:GetAttribute("StarDropInProgress") == true
end

local function fighterName(item)
    if type(item.Nickname) == "string" and item.Nickname ~= "" then
        return item.Nickname
    end
    return tostring(item.Name or "Fighter")
end

----------------------------------------------------------------------
-- Status (rendered by the panel once it exists)
----------------------------------------------------------------------
local Status = { Farm = "off", Fuse = "off", Hatch = "off", Trial = "off", Equip = "off", Click = "off", Game = "-", Perf = "off" }
local statusLabels = {}
-- Worker threads (the feature loops) must never touch GUI instances: in this executor they run
-- without the capability to access them ("cannot access 'Instance' (lacking capability Plugin)"),
-- and that error used to escape from setStatus and kill the loop. Workers only mark state dirty;
-- flushUi runs on a Heartbeat connection created by the main script thread and does the GUI writes.
local statusDirty, togglesDirty = false, false
local uiQueue = {} -- main-thread jobs queued by worker threads (image loading, avatar); run by flushUi
local applyToggles = function() end
local syncToggles = function() togglesDirty = true end
local flushFailures = 0
-- Assigned by the Auto Trial section. Returns true plus a short reason while Auto Trial has the character
-- (joining, inside a trial or its lobby, or travelling back), so Auto Farm and Auto Star stand still.
local trialOwnsPlayer = function() return false end

local function renderStatus()
    statusDirty = true
end

local function flushUi()
    if #uiQueue > 0 then
        local jobs = table.move(uiQueue, 1, #uiQueue, 1, {})
        table.clear(uiQueue)
        for _, job in ipairs(jobs) do
            local okJob, errJob = pcall(job)
            if not okJob then
                warn("[ABS] UI job failed: " .. tostring(errJob))
            end
        end
    end
    if statusDirty then
        statusDirty = false
        for name, label in pairs(statusLabels) do
            local text = Status[name]
            local ok, err = pcall(function() label.Text = text end)
            if not ok then
                flushFailures += 1
                if flushFailures == 1 or flushFailures % 300 == 0 then
                    warn(("[ABS] could not write the %s status label (x%d): %s"):format(name, flushFailures, tostring(err)))
                end
            end
        end
    end
    if togglesDirty then
        togglesDirty = false
        local ok, err = pcall(applyToggles)
        if not ok then
            flushFailures += 1
            if flushFailures == 1 or flushFailures % 300 == 0 then
                warn(("[ABS] could not update the switches (x%d): %s"):format(flushFailures, tostring(err)))
            end
        end
    end
end

local function setStatus(name, text)
    text = tostring(text)
    if Status[name] ~= text then
        Status[name] = text
        renderStatus()
    end
end

----------------------------------------------------------------------
-- Feature: Auto Farm  (Action:FireServer("AttackTarget", npcModel))
-- The game's own click handler (GameClient.lua ~4219) re-sends AttackTarget at the same
-- target until every fighter is assigned to it, and only then switches to Retreat.
-- This loop does the same, but never sends Retreat.
----------------------------------------------------------------------
local Farm = {
    Target = nil, LastFire = 0, Fires = 0,
    Candidate = nil,   -- mob picked or approached in the current step (blacklisted if the step errors)
    Stage = "idle",    -- where the farm step currently is (reported if the step hangs)
    ProgressAt = 0,    -- os.clock() of the last kill or Health drop (watchdog reference)
    Restarts = 0,      -- automatic restarts done by the watchdog
    LastIdleNote = 0,  -- throttle for idle log lines
    CycleAt = 0,       -- os.clock() of the last automatic off/on cycle
    LastHp = nil,      -- last Health seen on the current target
    LastDrop = 0,      -- os.clock() of the last Health drop on the current target
    Drops = 0,         -- Health drops seen on the current target
    StageAt = 0,       -- os.clock() when the current recovery stage started
    Recovery = 0,      -- 0 = none yet, 1 = attack re-sent
    HoldUntil = 0, LastTeleport = 0, LastServerNote = 0, LastStepAt = 0,
    Kills = 0, Skipped = 0,
    Blacklist = setmetatable({}, { __mode = "k" }),      -- [npcModel] = os.clock() expiry
    TeleportTries = setmetatable({}, { __mode = "k" }),  -- [npcModel] = teleports toward it so far
    Stalls = setmetatable({}, { __mode = "k" }),          -- [npcModel] = full resets that did not help
    Unreadable = setmetatable({}, { __mode = "k" }),      -- [object] = true when reading it raised an error
    TargetName = nil,
}

local HIT_FRESH_SECONDS = 1.5 -- a Health drop this recent counts as "hitting"

local function farmLog(message)
    if Config.Farm.Log then
        note("farm: " .. message)
    end
end

local function clearTarget()
    Farm.Target, Farm.LastHp = nil, nil
    Farm.Fires, Farm.LastFire = 0, 0
    Farm.Drops, Farm.Recovery = 0, 0
end

local function resetFarm()
    clearTarget()
    Farm.Candidate = nil
    Farm.ProgressAt = os.clock()
    Farm.CycleAt = os.clock()
    Farm.StageAt, Farm.LastDrop = 0, 0
    Farm.HoldUntil, Farm.LastTeleport, Farm.LastStepAt = 0, 0, 0
    table.clear(Farm.Blacklist)
    table.clear(Farm.TeleportTries)
    table.clear(Farm.Stalls)
    table.clear(Farm.Unreadable)
end

local function matchesWanted(npc)
    local wanted = Config.Farm.MobName
    return wanted == nil or npc.Name == wanted
end

-- Same Health attribute the game's own nameplates read; the castle shield counts as health too.
local function healthOf(npc)
    return (tonumber(npc:GetAttribute("Health")) or 0) + (tonumber(npc:GetAttribute("CastleShieldHealth")) or 0)
end

local function isDead(npc)
    return npc.Parent == nil
        or npc:GetAttribute("Defeated") == true
        or (tonumber(npc:GetAttribute("Health")) or 0) <= 0
end

-- CombatTargetRange.Compatible rejects mobs that belong to another trial, rift, castle or a raid
-- that is still preparing. Those can never be selected, so they must not be teleport targets.
local function compatibleNpc(npc)
    if CombatTargetRange and type(CombatTargetRange.Compatible) == "function" and not Runner.SkipGameModules then
        local ok, result = pcall(CombatTargetRange.Compatible, LocalPlayer, npc)
        if ok then
            return result == true
        end
    end
    return true
end

local function isBlacklisted(npc, now)
    local expiry = Farm.Blacklist[npc]
    if expiry == nil then
        return false
    end
    if now >= expiry then
        Farm.Blacklist[npc] = nil
        return false
    end
    return true
end

-- Reading .Name can raise "lacking capability Plugin" on some objects, so every Name read that
-- happens outside inspectNpc goes through this guarded, cached lookup.
local NameCache = setmetatable({}, { __mode = "k" })

local function npcLabel(npc)
    local cached = NameCache[npc]
    if cached then
        return cached
    end
    local ok, name = pcall(function() return npc.Name end)
    if ok and type(name) == "string" then
        NameCache[npc] = name
        return name
    end
    return "?"
end

local function blacklistNpc(npc, seconds, why)
    Farm.Blacklist[npc] = os.clock() + seconds
    Farm.Skipped += 1
    farmLog(("skipping %s for %ds: %s"):format(npcLabel(npc), seconds, why))
end

local function listPlayerFighters()
    local fighters = {}
    local root = Workspace:FindFirstChild(Config.Farm.FightersFolderName)
    local folder = root and root:FindFirstChild(tostring(LocalPlayer.UserId))
    if not folder then
        return fighters
    end
    local children = folder:GetChildren()
    for index = 1, math.min(#children, 200) do
        local child = children[index]
        if child:IsA("Model")
            and child:GetAttribute("IsPlayerFighter")
            and child:GetAttribute("OwnerUserId") == LocalPlayer.UserId then
            fighters[#fighters + 1] = child
        end
    end
    return fighters
end

local function countAssigned(fighters, target)
    local assigned = 0
    for _, fighter in ipairs(fighters) do
        local value = fighter:FindFirstChild("AssignedTarget")
        if value and value.Value == target then
            assigned += 1
        end
    end
    return assigned
end

local function shortNumber(value)
    value = tonumber(value) or 0
    if value >= 1e9 then
        return ("%.1fB"):format(value / 1e9)
    elseif value >= 1e6 then
        return ("%.1fM"):format(value / 1e6)
    elseif value >= 1e3 then
        return ("%.1fK"):format(value / 1e3)
    end
    return ("%d"):format(value)
end

local function teleportNear(root, npc)
    local part = npcRoot(npc)
    if not part then
        return false
    end
    root.CFrame = CFrame.new(part.Position + Config.Farm.StandOffset)
    root.AssemblyLinearVelocity = Vector3.zero
    return true
end

-- One mob is inspected inside its own pcall: an object the executor may not touch ("lacking
-- capability Plugin") is skipped instead of breaking the whole farm step.
local function inspectNpc(npc, root, now)
    if not (matchesWanted(npc) and validNpc(npc) and not isBlacklisted(npc, now) and compatibleNpc(npc)) then
        return nil
    end
    local part = npcRoot(npc)
    if not part then
        return nil
    end
    return part, (part.Position - root.Position).Magnitude, inSelectRange(npc, root)
end

-- Status for the "nothing to attack right now" cases, also logged (throttled) so the console shows
-- why the farm is idle.
local function idleNote(text)
    setStatus("Farm", text)
    local now = os.clock()
    if now - Farm.LastIdleNote >= 5 then
        Farm.LastIdleNote = now
        farmLog("idle: " .. text)
    end
end

-- Same effect as switching Auto Farm off and on: all target, blacklist, retry and unreadable state is
-- wiped. Kill and skip counters survive.
local function softRestart(stalledFor)
    local lastStatus = tostring(Status.Farm):gsub("\n", " | ")
    farmLog(("watchdog: no kill or damage for %.0fs (last status: %s), restarting the farm state"):format(stalledFor, lastStatus))
    local kills, skipped, restarts = Farm.Kills, Farm.Skipped, Farm.Restarts + 1
    resetFarm()
    Farm.Kills, Farm.Skipped, Farm.Restarts = kills, skipped, restarts
    Farm.HoldUntil = os.clock() + 0.5
    setStatus("Farm", ("watchdog restart #%d"):format(restarts))
end

-- One automatic off/on cycle: all target, blacklist, retry and unreadable state is wiped inside the
-- running loop (no second loop is spawned). Counters and the post-kill settle time survive.
local function cycleFarm()
    local kills, skipped, restarts, holdUntil = Farm.Kills, Farm.Skipped, Farm.Restarts, Farm.HoldUntil
    resetFarm()
    Farm.Kills, Farm.Skipped, Farm.Restarts, Farm.HoldUntil = kills, skipped, restarts, holdUntil
end

local function farmStep()
    local trialOwns, trialWhy = trialOwnsPlayer()
    if trialOwns then
        setStatus("Farm", "paused: " .. tostring(trialWhy))
        return
    end
    if uiBusy() then
        setStatus("Farm", "waiting (loading or star animation)")
        return
    end
    local root = getRoot()
    local container = Workspace:FindFirstChild(Config.Farm.NpcFolderName)
    if not (root and container) then
        clearTarget()
        setStatus("Farm", "waiting for character or LiveNPCs")
        return
    end
    local now = os.clock()
    -- The farm was paused (star animation, loading): do not count that time as "no damage".
    local pausedFor = now - Farm.LastStepAt
    if Farm.LastStepAt > 0 and pausedFor > 1 then
        Farm.LastDrop += pausedFor
        Farm.StageAt += pausedFor
        Farm.ProgressAt += pausedFor
    end
    Farm.LastStepAt = now
    Farm.Stage = "hold-check"
    if now < Farm.HoldUntil then
        return
    end
    -- Auto Star needs you next to the star, so while it runs the farm only fights what is in range.
    local holdPosition = Runner.Running.Hatch == true

    -- Cycle mode: keep switching the farm "off and on" by wiping its state on a timer.
    if Config.Farm.CycleMode and (now - Farm.CycleAt) >= Config.Farm.CycleSeconds then
        cycleFarm()
    end

    -- Watchdog: no kill and no Health drop for too long means the loop is wedged. Do what a manual
    -- off/on does (wipe all farm state), without needing the user to flip the switch.
    if not holdPosition and (now - Farm.ProgressAt) >= Config.Farm.WatchdogSeconds then
        softRestart(now - Farm.ProgressAt)
        return
    end

    -- 1. Keep the current target only while it is alive, valid and selectable.
    Farm.Stage = "keep-target"
    local target = Farm.Target
    if target then
        local okState, state = pcall(function()
            if isDead(target) then
                return "dead"
            end
            if not (target.Parent == container and validNpc(target) and matchesWanted(target) and inSelectRange(target, root)) then
                return "gone"
            end
            return "ok"
        end)
        if not okState then
            farmLog("target could not be read (" .. tostring(state) .. "), treating it as gone")
            state = "dead"
        end
        if state == "dead" then
            if Farm.LastHp ~= nil and Farm.LastHp > 0 then
                Farm.Kills += 1
                farmLog(("%s down (kills %d)"):format(tostring(Farm.TargetName), Farm.Kills))
            end
            clearTarget()
            if Config.Farm.RetreatAfterKill then
                Action:FireServer("Retreat") -- clear stale assignments
            end
            -- Return here: the next step runs after PostKillDelay. Before, the code fell through and
            -- sent AttackTarget at the next mob in the same frame as the Retreat, so the delay never applied.
            Farm.HoldUntil = now + Config.Farm.PostKillDelay
            Farm.ProgressAt = now
            setStatus("Farm", ("target down, settling (K%d)"):format(Farm.Kills))
            return
        elseif state == "gone" then
            farmLog(tostring(Farm.TargetName) .. " left range or is no longer valid")
            clearTarget()
            target = nil
        end
    end

    -- 2. Pick the next mob: nearest selectable one, else move toward the nearest reachable one.
    if not target then
        Farm.Stage = "pick-scan"
        local children = container:GetChildren()
        local nearestInRange, nearestInRangeDistance = nil, math.huge
        local nearestAny, nearestAnyDistance = nil, math.huge
        for index = 1, math.min(#children, 2000) do
            local npc = children[index]
            local blockedUntil = Farm.Unreadable[npc]
            if not (blockedUntil and now < blockedUntil) then
                local ok, part, distance, selectable = pcall(inspectNpc, npc, root, now)
                if not ok then
                    Farm.Unreadable[npc] = now + Config.Farm.UnreadableSeconds
                    farmLog("ignoring an object in " .. Config.Farm.NpcFolderName .. " that cannot be read: " .. tostring(part))
                elseif part then
                    if distance < nearestAnyDistance then
                        nearestAny, nearestAnyDistance = npc, distance
                    end
                    if selectable and distance < nearestInRangeDistance then
                        nearestInRange, nearestInRangeDistance = npc, distance
                    end
                end
            end
        end
        target = nearestInRange
        Farm.Candidate = nearestInRange or nearestAny
        if not target then
            if not nearestAny then
                idleNote(("no %s alive in world %s (respawn ~%ss)"):format(
                    Config.Farm.MobName or "mob", tostring(currentWorld()), tostring(gameSetting("NPCRespawnSeconds", 8))))
                return
            end
            if holdPosition then
                idleNote("none in range of the star (Auto Star holds position)")
                return
            end
            if not Config.Farm.Teleport then
                idleNote("none in range (teleport is off)")
                return
            end
            local tries = Farm.TeleportTries[nearestAny] or 0
            if tries >= Config.Farm.TeleportRetries then
                blacklistNpc(nearestAny, Config.Farm.SkipSeconds, "still not selectable after teleporting")
                Farm.TeleportTries[nearestAny] = nil
                return
            end
            if (now - Farm.LastTeleport) >= 0.5 and teleportNear(root, nearestAny) then
                Farm.TeleportTries[nearestAny] = tries + 1
                Farm.LastTeleport = now
            end
            idleNote("moving to " .. npcLabel(nearestAny))
            return
        end
        Farm.Target = target
        Farm.TargetName = npcLabel(target)
        Farm.Fires, Farm.LastFire = 0, 0
        Farm.Drops, Farm.Recovery = 0, 0
        Farm.LastHp = healthOf(target)
        Farm.LastDrop, Farm.StageAt = now, now
        Farm.TeleportTries[target] = nil
        farmLog(("target %s (HP %s)"):format(npcLabel(target), shortNumber(Farm.LastHp)))
    end

    -- 3. Make sure the fighters are assigned. The game's own click re-sends AttackTarget until
    -- every fighter is on the target; with "Send All Fighters" off, one assigned fighter is enough.
    Farm.Stage = "fighters"
    local okFighters, fighters = pcall(listPlayerFighters)
    if not okFighters then
        farmLog("could not read the fighters folder: " .. tostring(fighters))
        fighters = {}
    end
    local total = #fighters
    local expected = total
    if LocalPlayer:GetAttribute("Setting_SendAllFighters") == false then
        expected = math.min(total, 1)
    end
    local okAssigned, assigned = pcall(countAssigned, fighters, target)
    if not okAssigned then
        assigned = 0
    end

    local needFire
    local gap = Config.Farm.FireGap
    if total > 0 then
        needFire = assigned < expected
        if assigned >= expected then
            Farm.Fires = 0
        elseif Farm.Fires >= Config.Farm.MaxFastFires then
            gap = Config.Farm.Refire
        end
    else
        -- fighter folder not found or empty: fall back to a slow resend
        local combatTarget = LocalPlayer:FindFirstChild("CombatTarget")
        needFire = not (combatTarget and combatTarget.Value == target)
        gap = Config.Farm.Refire
    end

    if Config.Farm.CycleMode then
        -- spam: resend the attack every FireGap seconds whether or not the fighters look assigned
        needFire = true
        gap = Config.Farm.FireGap
    end

    Farm.Stage = "fire"
    if needFire and (now - Farm.LastFire) >= gap then
        Action:FireServer("AttackTarget", target)
        Farm.LastFire = now
        Farm.Fires += 1
    end

    -- 4. Verify that the mob is really losing health.
    Farm.Stage = "verify"
    local hp = healthOf(target)
    if Farm.LastHp ~= nil and hp < Farm.LastHp then
        Farm.LastDrop, Farm.StageAt, Farm.Recovery = now, now, 0
        Farm.ProgressAt = now
        Farm.Drops += 1
        Farm.Stalls[target] = nil
    end
    Farm.LastHp = hp
    local quiet = now - Farm.LastDrop

    if Config.Farm.HitCheck and quiet >= Config.Farm.HitTimeout and (now - Farm.StageAt) >= Config.Farm.HitTimeout then
        if Farm.Recovery == 0 then
            -- Stage 1: drop the assignment and send it again.
            farmLog(("no damage on %s for %.1fs (fighters %d/%d): re-sending the attack"):format(npcLabel(target), quiet, assigned, expected))
            Action:FireServer("Retreat")
            Action:FireServer("AttackTarget", target)
            Farm.LastFire, Farm.Fires = now, 1
            Farm.Recovery = 1
            Farm.StageAt = now
        else
            -- Stage 2: full reset (what toggling off/on did by hand). Only a mob that fails twice is skipped.
            local stalls = (Farm.Stalls[target] or 0) + 1
            Farm.Stalls[target] = stalls
            if stalls >= 2 then
                blacklistNpc(target, Config.Farm.SkipSeconds, "no damage even after a full reset")
            else
                farmLog(npcLabel(target) .. " still takes no damage: full reset and retry")
            end
            Action:FireServer("Retreat")
            clearTarget()
            Farm.HoldUntil = now + 1.5
            setStatus("Farm", "reset: no damage, retrying")
            return
        end
    end

    local maxHp = tonumber(target:GetAttribute("MaxHealth")) or hp
    local percent = maxHp > 0 and math.floor(hp / maxHp * 100 + 0.5) or 0
    local state
    if not Config.Farm.HitCheck then
        state = "check off"
    elseif Farm.Drops > 0 and quiet < HIT_FRESH_SECONDS then
        state = "hitting"
    elseif Farm.Drops == 0 then
        state = ("engaging %.0fs"):format(quiet)
    else
        state = ("NO HITS %.0fs"):format(quiet)
    end
    setStatus("Farm", ("%s\nHP %d%% | f %s | %s | K%d"):format(
        npcLabel(target), percent, total > 0 and ("%d/%d"):format(assigned, expected) or "?", state, Farm.Kills))
end

----------------------------------------------------------------------
-- Feature: Auto Trial  (kills the room's mobs, presses the room button, walks into the exit portal)
-- Sources, all from Place_117337409758030.rbxlx:
--   player attributes ActiveTrialId, TrialRoom, InTrialLobby ............ TrialClient
--   mob attributes TrialId, TrialRoomActive (mobs live in Workspace.LiveNPCs) ... CombatTargetRange.Compatible
--   Workspace.TrialRuntime.<ActiveTrialId>...CriticalGeometry.TrialButton ...... TrialGeometryReadyClient
--   tag TrialButtonExitPortal + attributes TrialButtonPortalEnabled, TrialId ... IslandPortals.ButtonExitNear
-- UNKNOWN: the saved place only holds the lobby of a run (the server builds each room at runtime), so
-- the class of TrialButton and how the server detects a press are not in the dump. pressTrialButton
-- therefore probes what the button really contains, logs it once, and uses every method that exists.
----------------------------------------------------------------------
local Trial = {
    Target = nil, TargetName = nil, LastHp = nil,
    LastFire = 0, LastDrop = 0, Recovery = 0,
    HoldUntil = 0, LastTeleport = 0,
    ClearedAt = nil, LastButton = 0, LastPortal = 0,
    Kills = 0, Presses = 0, LastRoom = nil,
    Blacklist = setmetatable({}, { __mode = "k" }),      -- [npcModel] = os.clock() expiry
    TeleportTries = setmetatable({}, { __mode = "k" }),  -- [npcModel] = teleports toward it so far
    Probed = setmetatable({}, { __mode = "k" }),         -- [button] = true once its contents were logged
}

local function trialLog(message)
    if Config.Trial.Log then
        note("trial: " .. message)
    end
end

local function resetTrialRun()
    Trial.Target, Trial.TargetName, Trial.LastHp = nil, nil, nil
    Trial.LastFire, Trial.LastDrop, Trial.Recovery = 0, 0, 0
    Trial.HoldUntil, Trial.LastTeleport = 0, 0
    Trial.ClearedAt, Trial.LastButton, Trial.LastPortal = nil, 0, 0
    Trial.LastRoom = nil
    table.clear(Trial.Blacklist)
    table.clear(Trial.TeleportTries)
    table.clear(Trial.Probed)
end

----------------------------------------------------------------------
-- Trial session: what Auto Trial remembers around a run so Farm and Star can carry on afterwards.
--   idle -> entering (MenuEnter / portal Enter) -> inside (lobby, rooms, result) -> restoring (Travel + position) -> idle
-- Sources: TrialClient (TrialState NextAt / LastStartedAt, TrialAction events Result / Hide / Lobby / Notice / ReturnFailed,
-- the RETURN button = TrialAction "Return", the portal prompt = TrialAction "Enter" within TrialConfig.PortalDistance),
-- teleport menu code (TrialAction "MenuEnter", Action "Travel" <world id>).
-- UNKNOWN (server side, not in the dump): the earliest moment MenuEnter is accepted, whether Return is accepted in the
-- middle of a run, and whether the world id of "Travel" equals the CurrentWorld attribute. The log shows each of them.
----------------------------------------------------------------------
local TrialAction = gameRemotes:FindFirstChild("TrialAction")
if TrialAction and not TrialAction:IsA("RemoteEvent") then
    TrialAction = nil
end
local TrialConfig = safeRequire("TrialConfig")

-- TrialConfig value, or the number copied from the dump when the module cannot be required.
local function trialSetting(key, default)
    local value = TrialConfig and tonumber(TrialConfig[key])
    return value or default
end

local Session = {
    Active = false,      -- Auto Trial has the character
    Phase = "idle",      -- idle | entering | inside | restoring
    Home = nil,          -- { World, CFrame }: last spot seen outside any trial
    HomeAt = 0,
    Key = nil, HandledKey = nil,
    StartedAt = 0, Deadline = 0, LastEnter = 0, EnterTries = 0, EnterText = nil,
    GoneSince = nil, RestoreAt = 0, LastTravel = 0, TravelTries = 0, LastPlace = 0, PlaceTries = 0,
    ResultSeen = false, ResultFor = nil, ResultAt = 0, ResultText = nil,
    LastReturn = 0, ReturnTries = 0, LimitLogged = false,
    LastNotice = nil,
}

local function resetSession()
    Session.Active, Session.Phase = false, "idle"
    Session.Key, Session.GoneSince = nil, nil
    Session.StartedAt, Session.Deadline, Session.LastEnter, Session.EnterTries, Session.EnterText = 0, 0, 0, 0, nil
    Session.RestoreAt, Session.LastTravel, Session.TravelTries, Session.LastPlace, Session.PlaceTries = 0, 0, 0, 0, 0
    Session.ResultSeen, Session.ResultFor, Session.ResultAt, Session.ResultText = false, nil, 0, nil
    Session.LastReturn, Session.ReturnTries, Session.LimitLogged = 0, 0, false
end

local function resetTrial()
    resetTrialRun()
    resetSession()
    Session.HandledKey = nil
end

local function inTrialLobby()
    return LocalPlayer:GetAttribute("TrialWaitingLobbyId") ~= nil
        or LocalPlayer:GetAttribute("InTrialLobby") == true
end

local function trialAttrsPresent()
    return LocalPlayer:GetAttribute("ActiveTrialId") ~= nil or inTrialLobby()
end

trialOwnsPlayer = function()
    if not Runner.Running.Trial then
        return false
    end
    if Session.Active then
        return true, "Auto Trial (" .. Session.Phase .. ")"
    end
    if trialAttrsPresent() then
        return true, "Auto Trial (inside a trial)"
    end
    return false
end

-- The Trial Chamber window, from TrialState (same attributes TrialClient reads): returns a key (the start time) and the
-- seconds left until it opens (0 once it has opened and the lobby grace is still running), or nil outside a window.
local function trialWindow()
    local state = ReplicatedStorage:FindFirstChild("TrialState")
    if not state then
        return nil
    end
    local now = Workspace:GetServerTimeNow()
    local nextAt = tonumber(state:GetAttribute("NextAt"))
    local startedAt = tonumber(state:GetAttribute("LastStartedAt"))
    local lead = math.min(Config.Trial.JoinLeadSeconds, trialSetting("WarningSeconds", 60))
    if nextAt and nextAt > now and (nextAt - now) <= lead then
        return math.floor(nextAt + 0.5), nextAt - now
    end
    if startedAt and startedAt <= now and (now - startedAt) < trialSetting("LobbyGraceSeconds", 60) then
        return math.floor(startedAt + 0.5), 0
    end
    return nil
end

local function scheduleText()
    local state = ReplicatedStorage:FindFirstChild("TrialState")
    local nextAt = state and tonumber(state:GetAttribute("NextAt"))
    if nextAt then
        local left = nextAt - Workspace:GetServerTimeNow()
        if left > 0 then
            return ("waiting: Trial Chamber opens in %02d:%02d"):format(math.floor(left / 60), math.floor(left % 60))
        end
    end
    return "waiting: not inside a Trial Chamber run"
end

local function sampleHome(root, now, force)
    if not force and (now - Session.HomeAt) < 0.5 then
        return
    end
    if not isFiniteVector3(root.Position) then
        return
    end
    Session.Home = { World = currentWorld(), CFrame = root.CFrame }
    Session.HomeAt = now
end

-- Same lookup as the portal prompt in TrialClient.
local function trialPortalPart()
    local map = Workspace:FindFirstChild("1 Namei Planet Map")
    local portal = map and map:FindFirstChild("TrialChamberPortal")
    local named = portal and portal:FindFirstChild("PortalTrialChamberNamei")
    if not named then
        return nil
    end
    local part = named:FindFirstChild("IslandGateTrigger", true) or named:FindFirstChildWhichIsA("BasePart", true)
    if part and part:IsA("BasePart") and isFiniteVector3(part.Position) then
        return part
    end
    return nil
end

local function tryEnter(root, now)
    Session.LastEnter = now
    Session.EnterTries += 1
    local tries = Session.EnterTries
    if tries <= 2 or not Config.Trial.PortalFallback then
        TrialAction:FireServer("MenuEnter")
        return ("sent MenuEnter (try %d)"):format(tries)
    end
    local part = trialPortalPart()
    if not part then
        TrialAction:FireServer("MenuEnter")
        return ("sent MenuEnter (try %d, portal part not found)"):format(tries)
    end
    if (root.Position - part.Position).Magnitude > trialSetting("PortalDistance", 13) - 3 then
        root.CFrame = CFrame.new(part.Position + Vector3.new(0, 3, 0))
        root.AssemblyLinearVelocity = Vector3.zero
        return ("moved to the Trial Chamber portal (try %d)"):format(tries)
    end
    TrialAction:FireServer("Enter")
    return ("sent Enter at the portal (try %d)"):format(tries)
end

-- The game's own RETURN (TrialClient: TrialAction:FireServer("Return")), resent until the run is left.
local function sendReturn(now, why)
    if not TrialAction then
        return
    end
    local gap = Config.Trial.ReturnGap
    if Session.ReturnTries >= 3 then
        gap = math.max(gap, 5)
    end
    if (now - Session.LastReturn) < gap then
        return
    end
    Session.LastReturn = now
    Session.ReturnTries += 1
    TrialAction:FireServer("Return")
    if Session.ReturnTries == 1 or Session.ReturnTries % 10 == 0 then
        trialLog(("%s: sent Return (x%d)"):format(why, Session.ReturnTries))
    end
end

local function finishSession(now)
    trialLog(("back at the farm after %.0fs"):format(now - Session.StartedAt))
    resetSession()
    resetFarm()
    Action:FireServer("Retreat") -- clear fighter assignments left over from the trial
    setStatus("Trial", scheduleText())
end

-- Runs while no ActiveTrialId is set: schedules the join, waits in the lobby, and puts you back afterwards.
local function trialOutside(now)
    local root = getRoot()
    if not root then
        setStatus("Trial", "waiting for the character")
        return
    end
    local lobby = inTrialLobby()

    if not Session.Active then
        if lobby then
            Session.Active, Session.Phase, Session.GoneSince = true, "inside", nil
            Session.Key, Session.StartedAt = (trialWindow()), now
            trialLog("in the trial lobby already: taking over")
            setStatus("Trial", "in the lobby, waiting for the run to start")
            return
        end
        if not uiBusy() then
            sampleHome(root, now, false)
            if Config.Trial.AutoJoin and TrialAction then
                local key, lead = trialWindow()
                local handled = Session.HandledKey
                if key and not (handled and math.abs(key - handled) <= 120) then
                    sampleHome(root, now, true)
                    Session.Active, Session.Phase, Session.Key = true, "entering", key
                    Session.StartedAt = now
                    Session.Deadline = now + lead + trialSetting("LobbyGraceSeconds", 60) + 5
                    Session.LastEnter, Session.EnterTries, Session.EnterText = 0, 0, nil
                    trialLog(("Trial Chamber opens in %.0fs: joining (home is world %s)"):format(
                        lead, tostring(Session.Home and Session.Home.World)))
                end
            end
        end
        if not Session.Active then
            setStatus("Trial", scheduleText())
            return
        end
    end

    if Session.Phase == "entering" then
        if lobby then
            Session.Phase, Session.GoneSince = "inside", nil
            trialLog("joined the trial lobby")
            setStatus("Trial", "in the lobby, waiting for the run to start")
            return
        end
        if now >= Session.Deadline then
            trialLog("could not enter before the lobby grace ended, going back")
            Session.HandledKey = Session.Key
            Session.Phase, Session.RestoreAt = "restoring", now
            return
        end
        if (now - Session.LastEnter) >= Config.Trial.EnterGap then
            Session.EnterText = tryEnter(root, now)
            if Session.EnterTries <= 6 or Session.EnterTries % 10 == 0 then
                trialLog(Session.EnterText)
            end
        end
        setStatus("Trial", ("joining the Trial Chamber\n%s"):format(tostring(Session.EnterText or "waiting for the first try")))
        return
    end

    if Session.Phase == "inside" then
        if lobby then
            Session.GoneSince = nil
            setStatus("Trial", "in the lobby, waiting for the run to start")
            return
        end
        Session.GoneSince = Session.GoneSince or now
        if (now - Session.GoneSince) < Config.Trial.GoneDebounce then
            setStatus("Trial", "leaving the trial")
            return
        end
        Session.HandledKey = Session.Key or Session.HandledKey
        Session.Phase, Session.RestoreAt = "restoring", now
        trialLog("the trial is over")
    end

    -- restoring
    if lobby then
        Session.Phase, Session.GoneSince = "inside", nil
        return
    end
    if (now - Session.RestoreAt) < Config.Trial.RestoreSettle then
        setStatus("Trial", "out of the trial, settling")
        return
    end
    local home = Config.Trial.ReturnHome and Session.Home or nil
    if home and currentWorld() ~= home.World then
        if Session.TravelTries >= Config.Trial.TravelTries then
            trialLog(("could not travel back to world %s, staying here"):format(tostring(home.World)))
            home = nil
        else
            if (now - Session.LastTravel) >= Config.Trial.TravelGap then
                Session.LastTravel = now
                Session.TravelTries += 1
                Action:FireServer("Travel", home.World)
                trialLog(("travel back to world %s (try %d)"):format(tostring(home.World), Session.TravelTries))
            end
            setStatus("Trial", ("travelling back to world %s"):format(tostring(home.World)))
            return
        end
    end
    if home and (root.Position - home.CFrame.Position).Magnitude > Config.Trial.HomeTolerance then
        if Session.PlaceTries >= 3 then
            trialLog("could not get back to the saved spot, giving up on the position")
        else
            if (now - Session.LastPlace) >= 0.5 then
                Session.LastPlace = now
                Session.PlaceTries += 1
                root.CFrame = home.CFrame
                root.AssemblyLinearVelocity = Vector3.zero
            end
            setStatus("Trial", "back to the saved spot")
            return
        end
    end
    finishSession(now)
end

if TrialAction then
    table.insert(Runner.Connections, TrialAction.OnClientEvent:Connect(function(kind, payload)
        if kind == "Result" then
            local text = "ended"
            pcall(function()
                text = ("%s, room %s"):format(payload.Success and "VICTORY" or "DEFEAT", tostring(payload.Room))
            end)
            Session.ResultSeen, Session.ResultFor = true, LocalPlayer:GetAttribute("ActiveTrialId")
            Session.ResultAt, Session.ResultText = os.clock(), text
            trialLog("result: " .. text)
        elseif kind == "Hide" or kind == "Lobby" then
            Session.ResultSeen = false
        elseif kind == "ReturnFailed" then
            trialLog("the server refused Return for now")
        elseif (kind == "Notice" or kind == "Warning") and Runner.Running.Trial then
            Session.LastNotice = tostring(payload)
            trialLog("server " .. kind .. ": " .. Session.LastNotice)
        end
    end))
end

-- Nearest living mob of this run and how many are alive. Every mob is read inside its own pcall.
local function nearestTrialMob(container, root, trialId, now)
    local children = container:GetChildren()
    local best, bestDistance, alive = nil, math.huge, 0
    for index = 1, math.min(#children, 2000) do
        local npc = children[index]
        local ok, part = pcall(function()
            if not (npc:IsA("Model") and npc:GetAttribute("IsGameNPC")) then
                return nil
            end
            if npc:GetAttribute("TrialId") ~= trialId then
                return nil
            end
            if npc:GetAttribute("TrialRoomActive") == false then
                return nil
            end
            if isDead(npc) then
                return nil
            end
            return npcRoot(npc)
        end)
        if ok and part then
            local expiry = Trial.Blacklist[npc]
            if not (expiry and now < expiry) then
                alive += 1
                local distance = (part.Position - root.Position).Magnitude
                if distance < bestDistance then
                    best, bestDistance = npc, distance
                end
            end
        end
    end
    return best, alive
end

local function trialFight(root, container, trialId, nearest, now)
    local target = Trial.Target
    if target then
        local okState, state = pcall(function()
            if isDead(target) then
                return "dead"
            end
            if target.Parent ~= container or target:GetAttribute("TrialId") ~= trialId then
                return "gone"
            end
            return "ok"
        end)
        if not okState then
            state = "dead"
        end
        if state ~= "ok" then
            if state == "dead" and Trial.LastHp ~= nil and Trial.LastHp > 0 then
                Trial.Kills += 1
                trialLog(("%s down (kills %d)"):format(tostring(Trial.TargetName), Trial.Kills))
            end
            Trial.Target, Trial.LastHp, Trial.Recovery = nil, nil, 0
            if Config.Farm.RetreatAfterKill then
                Action:FireServer("Retreat") -- clear stale assignments, same as Auto Farm
            end
            Trial.HoldUntil = now + Config.Trial.PostKillDelay
            return
        end
    else
        target = nearest
        Trial.Target, Trial.TargetName = target, npcLabel(target)
        Trial.LastHp = healthOf(target)
        Trial.LastFire, Trial.LastDrop, Trial.Recovery = 0, now, 0
        trialLog(("target %s (HP %s)"):format(Trial.TargetName, shortNumber(Trial.LastHp)))
    end

    if not npcRoot(target) then
        Trial.Blacklist[target] = now + Config.Farm.SkipSeconds
        Trial.Target, Trial.LastHp = nil, nil
        return
    end

    -- Not selectable from here: move next to it (same rule as Auto Farm), give up on it after a few tries.
    if not inSelectRange(target, root) then
        local tries = Trial.TeleportTries[target] or 0
        if tries >= Config.Farm.TeleportRetries then
            Trial.Blacklist[target] = now + Config.Farm.SkipSeconds
            Trial.TeleportTries[target] = nil
            Trial.Target, Trial.LastHp = nil, nil
            trialLog(tostring(Trial.TargetName) .. " still not selectable after teleporting, skipping it")
            return
        end
        if (now - Trial.LastTeleport) >= 0.5 and teleportNear(root, target) then
            Trial.TeleportTries[target] = tries + 1
            Trial.LastTeleport = now
        end
        setStatus("Trial", ("room %s: moving to %s"):format(tostring(LocalPlayer:GetAttribute("TrialRoom")), tostring(Trial.TargetName)))
        return
    end
    Trial.TeleportTries[target] = nil

    if (now - Trial.LastFire) >= Config.Farm.FireGap then
        Action:FireServer("AttackTarget", target)
        Trial.LastFire = now
    end

    -- Verify that the mob really loses health: resend once, then skip it.
    local hp = healthOf(target)
    if Trial.LastHp ~= nil and hp < Trial.LastHp then
        Trial.LastDrop, Trial.Recovery = now, 0
    end
    Trial.LastHp = hp
    if Config.Farm.HitCheck and (now - Trial.LastDrop) >= Config.Farm.HitTimeout then
        if Trial.Recovery == 0 then
            Action:FireServer("Retreat")
            Action:FireServer("AttackTarget", target)
            Trial.LastFire, Trial.LastDrop, Trial.Recovery = now, now, 1
            trialLog("no damage on " .. tostring(Trial.TargetName) .. ": re-sending the attack")
        else
            Trial.Blacklist[target] = now + Config.Farm.SkipSeconds
            Action:FireServer("Retreat")
            Trial.Target, Trial.LastHp = nil, nil
            trialLog(tostring(Trial.TargetName) .. " takes no damage even after a resend, skipping it")
            return
        end
    end

    local maxHp = tonumber(target:GetAttribute("MaxHealth")) or hp
    local percent = maxHp > 0 and math.floor(hp / maxHp * 100 + 0.5) or 0
    setStatus("Trial", ("room %s: %s\nHP %d%% | K%d"):format(
        tostring(LocalPlayer:GetAttribute("TrialRoom")), tostring(Trial.TargetName), percent, Trial.Kills))
end

-- A BasePart that stands for the button (the button may be a part, a model, or a prompt/detector inside one).
local function buttonPart(button)
    if button:IsA("BasePart") then
        return button
    end
    if button:IsA("ProximityPrompt") or button:IsA("ClickDetector") then
        return button.Parent and buttonPart(button.Parent) or nil
    end
    if button:IsA("Model") and button.PrimaryPart then
        return button.PrimaryPart
    end
    return button:FindFirstChildWhichIsA("BasePart", true)
end

local function findInside(button, className)
    if button:IsA(className) then
        return button
    end
    return button:FindFirstChildWhichIsA(className, true)
end

-- The closest object named TrialButton under this run's folder (name from TrialGeometryReadyClient).
local function findTrialButton(trialId, root)
    local runtime = Workspace:FindFirstChild("TrialRuntime")
    local run = runtime and runtime:FindFirstChild(trialId)
    if not run then
        return nil
    end
    local descendants = run:GetDescendants()
    local best, bestDistance = nil, math.huge
    for index = 1, math.min(#descendants, 20000) do
        local item = descendants[index]
        -- reading .Name can raise "lacking capability Plugin" on some objects, so it stays inside a pcall
        local okName, isButton = pcall(function()
            return item.Name == "TrialButton"
        end)
        if okName and isButton then
            local okPart, part = pcall(buttonPart, item)
            if okPart and part then
                local distance = (part.Position - root.Position).Magnitude
                if distance < bestDistance then
                    best, bestDistance = item, distance
                end
            end
        end
    end
    return best
end

local function pressTrialButton(root, button)
    local part = buttonPart(button)
    if not part then
        return false
    end
    local prompt = findInside(button, "ProximityPrompt")
    local click = findInside(button, "ClickDetector")
    if not Trial.Probed[button] then
        Trial.Probed[button] = true
        trialLog(("TrialButton %s (%s): ProximityPrompt=%s ClickDetector=%s. Standing on it and firing what exists."):format(
            button:GetFullName(), button.ClassName, tostring(prompt ~= nil), tostring(click ~= nil)))
    end
    -- Stand on the part so a Touched event or a distance check on the server sees the character.
    root.CFrame = CFrame.new(part.Position + Config.Trial.ButtonStandOffset)
    root.AssemblyLinearVelocity = Vector3.zero
    if prompt and type(env.fireproximityprompt) == "function" then
        pcall(env.fireproximityprompt, prompt)
    end
    if click and type(env.fireclickdetector) == "function" then
        pcall(env.fireclickdetector, click)
    end
    if type(env.firetouchinterest) == "function" then
        pcall(env.firetouchinterest, root, part, 0)
        pcall(env.firetouchinterest, root, part, 1)
    end
    return true
end

-- Same filter as IslandPortals.ButtonExitNear: tagged, enabled, and belonging to this run.
local function findEnabledPortal(trialId)
    local tagged = CollectionService:GetTagged("TrialButtonExitPortal")
    for index = 1, math.min(#tagged, 200) do
        local portal = tagged[index]
        local ok, usable = pcall(function()
            return portal:IsA("BasePart") and portal:IsDescendantOf(Workspace)
                and portal:GetAttribute("TrialButtonPortalEnabled") == true
                and portal:GetAttribute("TrialId") == trialId
        end)
        if ok and usable then
            return portal
        end
    end
    return nil
end

local function trialStep()
    local trialId = LocalPlayer:GetAttribute("ActiveTrialId")
    if trialId == nil then
        resetTrialRun()
        trialOutside(os.clock())
        return
    end
    Session.Phase, Session.GoneSince = "inside", nil
    if not Session.Active then
        Session.Active, Session.Key, Session.StartedAt = true, (trialWindow()), os.clock()
        trialLog("already inside a trial: taking over")
    end
    if uiBusy() then
        setStatus("Trial", "waiting (loading or star animation)")
        return
    end
    local room = LocalPlayer:GetAttribute("TrialRoom")
    if room ~= Trial.LastRoom then
        Trial.LastRoom = room
        Trial.ClearedAt, Trial.Target, Trial.LastHp = nil, nil, nil
        table.clear(Trial.Probed)
        trialLog("room " .. tostring(room))
    end
    if Session.ResultSeen and Session.ResultFor == trialId then
        local resultNow = os.clock()
        setStatus("Trial", ("result: %s\nleaving"):format(tostring(Session.ResultText)))
        if Config.Trial.AutoReturn and (resultNow - Session.ResultAt) >= Config.Trial.ReturnDelay then
            sendReturn(resultNow, "result screen")
        end
        return
    end
    if room == 0 or (room == nil and LocalPlayer:GetAttribute("InTrialLobby") == true) then
        setStatus("Trial", "in the lobby, waiting for the run to start")
        return
    end
    local root = getRoot()
    local container = Workspace:FindFirstChild(Config.Farm.NpcFolderName)
    if not (root and container) then
        setStatus("Trial", "waiting for character or LiveNPCs")
        return
    end
    local now = os.clock()

    -- 1. Kill every live mob of this run.
    if Config.Trial.KillMobs then
        local nearest = nearestTrialMob(container, root, trialId, now)
        if nearest or Trial.Target then
            Trial.ClearedAt = nil
            if now < Trial.HoldUntil then
                setStatus("Trial", ("room %s: settling (K%d)"):format(tostring(room), Trial.Kills))
                return
            end
            trialFight(root, container, trialId, nearest, now)
            return
        end
    end

    -- 2. No live mob: give a wave-based room a moment, then use the portal or the button.
    if Trial.ClearedAt == nil then
        Trial.ClearedAt = now
    end
    if (now - Trial.ClearedAt) < Config.Trial.ClearSettle then
        setStatus("Trial", ("room %s: clear, settling"):format(tostring(room)))
        return
    end

    local roomLimit = math.floor(tonumber(Config.Trial.RoomLimit) or 0)
    local roomNumber = tonumber(room)
    if roomLimit > 0 and roomNumber and roomNumber >= roomLimit then
        if not Session.LimitLogged then
            Session.LimitLogged = true
            trialLog(("room limit %d reached and room %d is clear: leaving"):format(roomLimit, roomNumber))
        end
        sendReturn(now, "room limit")
        setStatus("Trial", ("room %d cleared, limit %d reached\nleaving (Return x%d)"):format(roomNumber, roomLimit, Session.ReturnTries))
        return
    end

    if Config.Trial.UsePortal then
        local portal = findEnabledPortal(trialId)
        if portal then
            if (now - Trial.LastPortal) >= Config.Trial.PortalGap then
                Trial.LastPortal = now
                root.CFrame = CFrame.new(portal.Position + Config.Trial.PortalStandOffset)
                root.AssemblyLinearVelocity = Vector3.zero
                trialLog("exit portal is enabled: moving into it")
            end
            setStatus("Trial", ("room %s: exit portal open"):format(tostring(room)))
            return
        end
    end

    if Config.Trial.PressButton then
        if (now - Trial.LastButton) >= Config.Trial.ButtonGap then
            Trial.LastButton = now
            local button = findTrialButton(trialId, root)
            if button then
                local ok, err = pcall(pressTrialButton, root, button)
                if ok then
                    Trial.Presses += 1
                    setStatus("Trial", ("room %s: pressed the button (x%d)"):format(tostring(room), Trial.Presses))
                else
                    setStatus("Trial", "button press failed: " .. tostring(err))
                end
            else
                setStatus("Trial", ("room %s: no mob, no TrialButton and no open portal yet"):format(tostring(room)))
            end
        end
        return
    end
    setStatus("Trial", ("room %s: clear, nothing enabled to do"):format(tostring(room)))
end

----------------------------------------------------------------------
-- Feature: Auto Equip Best  (Action:FireServer("Equip", uid) toggles ONE fighter, GameClient.lua ~3178)
-- "Best" = highest rarity (GameConfig.RarityOrder), then higher Level, then UID so the order is stable.
-- The server's own "EquipBest" action is not used: how it ranks fighters is not in the client dump.
-- Slots: snapshot.EquipCapacity, falling back to GameConfig.Game.StartingEquipSlots (3 in this dump).
-- Unequips are sent first so the slots are free for the equips.
----------------------------------------------------------------------
local Equip = { LastPlan = nil, Stuck = 0, Swaps = 0 }

local function betterFighter(a, b)
    local rankA, rankB = rarityRankOf(a.Rarity), rarityRankOf(b.Rarity)
    if rankA ~= rankB then
        return rankA > rankB
    end
    if Config.Equip.TieByLevel then
        local levelA, levelB = tonumber(a.Level) or 1, tonumber(b.Level) or 1
        if levelA ~= levelB then
            return levelA > levelB
        end
    end
    return tostring(a.UID) < tostring(b.UID)
end

local function equipStep()
    local okSnapshot, snapshot = pcall(GetSnapshot.InvokeServer, GetSnapshot)
    if not okSnapshot or type(snapshot) ~= "table" or type(snapshot.Inventory) ~= "table" then
        setStatus("Equip", "snapshot unavailable, retrying")
        return
    end
    local capacity = tonumber(snapshot.EquipCapacity) or gameSetting("StartingEquipSlots", nil)
    if not capacity then
        setStatus("Equip", "equip capacity unknown (not in the snapshot or GameConfig)")
        return
    end
    capacity = math.floor(capacity)
    if capacity < 1 then
        setStatus("Equip", "no equip slots")
        return
    end

    local inventory = snapshot.Inventory
    local fighters = {}
    for index = 1, math.min(#inventory, 5000) do
        local item = inventory[index]
        if type(item) == "table" and item.UID ~= nil then
            fighters[#fighters + 1] = item
        end
    end
    if #fighters == 0 then
        setStatus("Equip", "no fighters in the inventory")
        return
    end
    table.sort(fighters, betterFighter)

    local wanted = {}
    for index = 1, math.min(capacity, #fighters) do
        wanted[fighters[index].UID] = true
    end
    local toUnequip, toEquip = {}, {}
    for _, item in ipairs(fighters) do
        local equipped = item.Equipped and true or false
        if equipped and not wanted[item.UID] then
            toUnequip[#toUnequip + 1] = item
        elseif not equipped and wanted[item.UID] then
            toEquip[#toEquip + 1] = item
        end
    end

    local top = fighters[1]
    local topText = ("%s (%s)"):format(fighterName(top), tostring(top.Rarity))
    if #toUnequip == 0 and #toEquip == 0 then
        Equip.LastPlan, Equip.Stuck = nil, 0
        setStatus("Equip", ("best %d equipped\ntop: %s"):format(math.min(capacity, #fighters), topText))
        return
    end

    -- The same change planned again and again means the server is not applying it: stop instead of toggling forever.
    local parts = {}
    for _, item in ipairs(toUnequip) do
        parts[#parts + 1] = "-" .. tostring(item.UID)
    end
    for _, item in ipairs(toEquip) do
        parts[#parts + 1] = "+" .. tostring(item.UID)
    end
    local plan = table.concat(parts, ",")
    if plan == Equip.LastPlan then
        Equip.Stuck += 1
    else
        Equip.LastPlan, Equip.Stuck = plan, 0
    end
    if Equip.Stuck >= Config.Equip.StuckSteps then
        return "the server did not apply the same equip change " .. (Equip.Stuck + 1) .. " times, see the Game says line"
    end

    local sent = 0
    local function send(item)
        if sent >= Config.Equip.MaxToggles or not Runner.Running.Equip or Runner.Stopped then
            return
        end
        Action:FireServer("Equip", item.UID)
        sent += 1
        Equip.Swaps += 1
        task.wait(Config.Equip.SendGap)
    end
    for _, item in ipairs(toUnequip) do
        send(item)
    end
    for _, item in ipairs(toEquip) do
        send(item)
    end
    setStatus("Equip", ("swapping: -%d +%d (total %d)\ntop: %s"):format(#toUnequip, #toEquip, Equip.Swaps, topText))
end

----------------------------------------------------------------------
-- Feature: Auto Fuse  (Action:FireServer("Fuse", targetUID, {materialUID, ...}))
----------------------------------------------------------------------
local function fetchInventory()
    local ok, snapshot = pcall(GetSnapshot.InvokeServer, GetSnapshot)
    if not ok or type(snapshot) ~= "table" or type(snapshot.Inventory) ~= "table" then
        return nil
    end
    return snapshot.Inventory
end

local function fuseStep()
    local inventory = fetchInventory()
    if not inventory then
        setStatus("Fuse", "snapshot unavailable, retrying")
        return
    end

    local count = math.min(#inventory, 5000)
    local maxLevel = gameSetting("MaxFighterLevel", 80)
    local maxMaterialRank = rarityRankOf(Config.Fuse.MaterialMaxRarity)

    local target
    if Config.Fuse.TargetUid ~= nil then
        for index = 1, count do
            if inventory[index].UID == Config.Fuse.TargetUid then
                target = inventory[index]
                break
            end
        end
        if not target then
            return "chosen fighter not in inventory anymore"
        end
        if (tonumber(target.Level) or 1) >= maxLevel then
            return fighterName(target) .. " is at max level"
        end
    else
        local bestRank, bestLevel = -1, -1
        for index = 1, count do
            local item = inventory[index]
            local level = tonumber(item.Level) or 1
            if item.Equipped and level < maxLevel then
                local rank = rarityRankOf(item.Rarity)
                if rank > bestRank or (rank == bestRank and level > bestLevel) then
                    target, bestRank, bestLevel = item, rank, level
                end
            end
        end
        if not target then
            return "no equipped fighter below max level"
        end
    end

    local materials = {}
    for index = 1, count do
        local item = inventory[index]
        if item.UID ~= target.UID
            and not (item.Locked or item.Starter or item.Equipped)
            and not (Config.Fuse.SkipShiny and item.Shiny)
            and rarityRankOf(item.Rarity) <= maxMaterialRank then
            materials[#materials + 1] = item
        end
    end

    if #materials == 0 then
        setStatus("Fuse", ("waiting for materials (<= %s) for %s"):format(Config.Fuse.MaterialMaxRarity, fighterName(target)))
        return
    end

    table.sort(materials, function(a, b)
        local rankA, rankB = rarityRankOf(a.Rarity), rarityRankOf(b.Rarity)
        if rankA ~= rankB then
            return rankA < rankB
        end
        return (tonumber(a.Level) or 1) < (tonumber(b.Level) or 1)
    end)

    local uids = {}
    for index = 1, math.min(#materials, Config.Fuse.MaxMaterialsPerCall) do
        uids[index] = materials[index].UID
    end

    Action:FireServer("Fuse", target.UID, uids)
    setStatus("Fuse", ("fused %d into %s (Lv %s)"):format(#uids, fighterName(target), tostring(target.Level or 1)))
end

----------------------------------------------------------------------
-- Feature: Auto Star  (Action:FireServer("Gacha", worldIndex, gachaId))
----------------------------------------------------------------------
local Hatch = { Pending = false, SentAt = 0, Opened = 0, ArrivedAt = 0, NoYenUntil = 0 }

local function resolveGacha()
    local world = Config.Hatch.World or currentWorld()
    local worlds = GameConfig and GameConfig.Worlds
    local worldEntry = worlds and worlds[world]
    local gachas = worldEntry and worldEntry.Gachas
    if type(gachas) ~= "table" or #gachas == 0 then
        return nil, nil, "no stars listed for world " .. tostring(world)
    end
    local wanted = Config.Hatch.GachaId
    if wanted == nil then
        return world, gachas[1].Id, nil, gachas[1].TriggerName
    end
    for _, gacha in ipairs(gachas) do
        if gacha.Id == wanted then
            return world, gacha.Id, nil, gacha.TriggerName
        end
    end
    return nil, nil, ("star %q is not in world %s"):format(tostring(wanted), tostring(world))
end

-- The star part is the Workspace object named by GameConfig.Worlds[w].Gachas[i].TriggerName
-- (the game's StarDropClient measures your distance to it).
local StarParts, StarMisses = {}, {}

local function findStarPart(triggerName)
    if type(triggerName) ~= "string" then
        return nil
    end
    local cached = StarParts[triggerName]
    if cached and cached:IsDescendantOf(Workspace) then
        return cached
    end
    StarParts[triggerName] = nil
    local missedAt = StarMisses[triggerName]
    if missedAt and os.clock() - missedAt < 5 then
        return nil
    end
    local found = Workspace:FindFirstChild(triggerName, true)
    local part
    if found and found:IsA("BasePart") then
        part = found
    elseif found and found:IsA("Model") then
        part = found.PrimaryPart or found:FindFirstChildWhichIsA("BasePart", true)
    end
    if part and isFiniteVector3(part.Position) then
        StarParts[triggerName] = part
        StarMisses[triggerName] = nil
        return part
    end
    StarMisses[triggerName] = os.clock()
    return nil
end

-- Returns true when you are inside the star's open distance and the game has had time to notice.
local function standNearStar(part)
    local root = getRoot()
    if not root then
        return false
    end
    local limit = gameSetting("StarOpenDistance", 18) - Config.Hatch.StandMargin
    if (root.Position - part.Position).Magnitude > limit then
        root.CFrame = CFrame.new(part.Position + Config.Hatch.StandOffset)
        root.AssemblyLinearVelocity = Vector3.zero
        Hatch.ArrivedAt = os.clock()
        return false
    end
    return os.clock() - Hatch.ArrivedAt >= Config.Hatch.ArriveDelay
end

local function hatchStep()
    local trialOwns, trialWhy = trialOwnsPlayer()
    if trialOwns then
        Hatch.WasPaused = true
        setStatus("Hatch", "paused: " .. tostring(trialWhy))
        return
    end
    if Hatch.WasPaused then
        -- Auto Trial gave the character back: the star is walked to again and any old answer is forgotten
        Hatch.WasPaused, Hatch.Pending, Hatch.ArrivedAt, Hatch.NoYenUntil = false, false, 0, 0
    end
    if uiBusy() then
        return
    end
    if os.clock() < Hatch.NoYenUntil then
        return -- out of yen: stay on, retry when the wait is over
    end
    if Hatch.Pending then
        if os.clock() - Hatch.SentAt < Config.Hatch.ResultTimeout then
            return
        end
        Hatch.Pending = false
        setStatus("Hatch", "no result from server, retrying")
    end
    local world, gachaId, problem, triggerName = resolveGacha()
    if not world then
        return problem
    end
    if Config.Hatch.MoveToStar then
        local part = findStarPart(triggerName)
        if part then
            if not standNearStar(part) then
                setStatus("Hatch", ("moving to %s"):format(tostring(triggerName)))
                return
            end
        else
            setStatus("Hatch", ("star part %s not found, opening from where you stand"):format(tostring(triggerName)))
        end
    end
    Hatch.Pending = true
    Hatch.SentAt = os.clock()
    Action:FireServer("Gacha", world, gachaId)
    setStatus("Hatch", ("%s (world %s), opened: %d"):format(gachaId, tostring(world), Hatch.Opened))
end

----------------------------------------------------------------------
-- Feature: Auto Click  (the round damage-per-click button of the HUD, as a request)
-- Sources: GameClient.lua ~490 (HUD button) and ~4258 (key E) both do Action:FireServer("DPC");
-- DamageResult(damage, _, _, "CLICK", target, ...) is the server's answer to an accepted click (GameClient.lua ~3532);
-- the button's press animation is connectHudButton (GameClient.lua ~297): its UIScale goes 0.88, then 1.08
-- (Back, 0.15 s), then 1 (0.09 s). GameConfig.Game.DPCMaxClicksPerSecond (6 in this dump) is the game's own number.
-- UNKNOWN: whether the server enforces that number, and which target a click hits (the fighters' current combat
-- target, so keep Auto Farm assigning one). "hits confirmed" in the status is what the server really accepted.
-- Pacing is a token bucket on os.clock(), run once per frame, so the rate holds when a frame runs late.
-- It is one table on purpose: the main chunk is close to Luau's limit of 200 local variables.
----------------------------------------------------------------------
local Click = {
    Sent = 0, Hits = 0, Bucket = 1, LastTick = nil,
    WindowAt = 0, WindowSent = 0, WindowHits = 0, RateSent = 0, RateHits = 0, StatusAt = 0,
    LastPulse = 0, PulseId = 0, Buttons = {}, NextFind = 0,
    DamageResult = gameRemotes and gameRemotes:FindFirstChild(Config.Remotes.DamageResult),
}

function Click.rate()
    local rate = 1000 / math.clamp(tonumber(Config.Click.DelayMs) or 5, 1, 50)
    if Config.Click.CapAtGameLimit then
        local limit = gameSetting("DPCMaxClicksPerSecond", nil)
        if limit and limit > 0 and limit < rate then
            return limit, true
        end
    end
    return rate, false
end

function Click.reset()
    Click.Sent, Click.Hits, Click.Bucket, Click.LastTick = 0, 0, 1, nil
    Click.WindowAt, Click.WindowSent, Click.WindowHits = 0, 0, 0
    Click.RateSent, Click.RateHits, Click.StatusAt, Click.LastPulse = 0, 0, 0, 0
end

if Click.DamageResult and Click.DamageResult:IsA("RemoteEvent") then
    table.insert(Runner.Connections, Click.DamageResult.OnClientEvent:Connect(function(_, _, _, kind)
        if kind == "CLICK" then
            Click.Hits += 1
        end
    end))
end

-- Every GuiButton named DPCButton under PlayerGui (the HUD builds it as <label>.."Button", GameClient.lua ~354).
function Click.findButtons()
    local found = {}
    local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not playerGui then
        return found
    end
    local descendants = playerGui:GetDescendants()
    for index = 1, math.min(#descendants, 20000) do
        local item = descendants[index]
        local ok, isButton = pcall(function()
            return item.Name == "DPCButton" and item:IsA("GuiButton")
        end)
        if ok and isButton then
            found[#found + 1] = item
            if #found >= 4 then
                break
            end
        end
    end
    return found
end

-- One press animation, same values as the game's own. Runs on the main thread (queued through uiQueue).
function Click.pulse()
    local now = os.clock()
    local first = Click.Buttons[1]
    if not (first and first.Parent) then
        if now < Click.NextFind then
            return
        end
        Click.NextFind = now + 2
        Click.Buttons = Click.findButtons()
    end
    local tweens = game:GetService("TweenService")
    Click.PulseId += 1
    local id = Click.PulseId
    for _, button in ipairs(Click.Buttons) do
        local scale = button.Parent and (button:FindFirstChild("UIScale") or button:FindFirstChildOfClass("UIScale"))
        if scale then
            scale.Scale = 0.88
            tweens:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.08 }):Play()
            task.delay(0.14, function()
                if scale.Parent and Click.PulseId == id then
                    tweens:Create(scale, TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }):Play()
                end
            end)
        end
    end
end

function Click.step()
    local now = os.clock()
    local rate, capped = Click.rate()
    local burst = math.clamp(math.ceil(rate * Config.Click.BurstSeconds), 2, 150)
    local last = Click.LastTick or now
    Click.LastTick = now
    Click.Bucket = math.min(Click.Bucket + (now - last) * rate, burst)

    local sentNow = 0
    while Click.Bucket >= 1 and sentNow < burst do
        Action:FireServer("DPC")
        Click.Bucket -= 1
        sentNow += 1
    end
    Click.Sent += sentNow
    Click.WindowSent += sentNow

    if Config.Click.ShowPress and sentNow > 0 and (now - Click.LastPulse) >= Config.Click.PulseGap then
        Click.LastPulse = now
        uiQueue[#uiQueue + 1] = Click.pulse
    end

    if Click.WindowAt == 0 then
        Click.WindowAt, Click.WindowHits = now, Click.Hits
    end
    local elapsed = now - Click.WindowAt
    if elapsed >= 1 then
        Click.RateSent = Click.WindowSent / elapsed
        Click.RateHits = (Click.Hits - Click.WindowHits) / elapsed
        Click.WindowAt, Click.WindowSent, Click.WindowHits = now, 0, Click.Hits
    end
    if (now - Click.StatusAt) >= 0.25 then
        Click.StatusAt = now
        local confirmed = Click.DamageResult and ("%.0f/s"):format(Click.RateHits) or "n/a"
        setStatus("Click", ("sent %.0f/s of %.0f%s\nhits confirmed %s | total %d"):format(
            Click.RateSent, rate, capped and " (game limit)" or "", confirmed, Click.Sent))
    end
end

----------------------------------------------------------------------
-- Feature: Performance mode (graphics presets) and Walk Speed
-- Performance: every value a preset changes is saved first (Perf.Saved) and written back by "Off" and by Close.
-- Sweeps run in batches on a worker thread (Config.Performance.BatchSize objects per frame) and only touch Workspace
-- and Lighting objects, never GUI. Objects the game spawns later are handled by DescendantAdded while a preset is on.
-- UNKNOWN until it runs in the game: whether this executor lets scripts write settings().Rendering.QualityLevel and
-- Terrain.Decoration. Both are pcall-wrapped and the status line counts what was refused.
-- Lighting.Technology cannot be changed from a script, so it is left alone.
-- Emit() ignores Enabled, so "off" also sets the emitter Lifetime to 0; "half" only halves continuous Rate (bursts stay).
-- Objects the game parks outside Workspace lose their saved entry (DescendantRemoving) and keep the reduced values
-- until the game rebuilds them.
-- Walk speed: Humanoid.WalkSpeed is held every Heartbeat, so a game script that resets it loses; Off or Close gives the
-- value seen when the feature took the Humanoid back.
-- One table each on purpose: the main chunk is close to Luau's limit of 200 local variables.
----------------------------------------------------------------------
local Perf = {
    Order = { "Off", "Medium", "Low", "Potato" },
    Presets = {
        -- level = settings().Rendering.QualityLevel (1 to 21). UNCALIBRATED: the levels and what each flag buys on your PC.
        Medium = { level = 5, shadowsOff = true, post = "heavy", particles = "half", lightsOff = false, atmosphereOff = false,
            calmWater = true, noReflect = false, fastMeshes = false, flatMaterials = false, hideDecals = false },
        Low = { level = 1, shadowsOff = true, post = "all", particles = "off", lightsOff = true, atmosphereOff = true,
            calmWater = true, noReflect = true, fastMeshes = true, flatMaterials = false, hideDecals = false },
        Potato = { level = 1, shadowsOff = true, post = "all", particles = "off", lightsOff = true, atmosphereOff = true,
            calmWater = true, noReflect = true, fastMeshes = true, flatMaterials = true, hideDecals = true },
    },
    Saved = {},      -- [object] = { [property] = original value }
    Active = nil,    -- the preset table while one is applied
    Gen = 0,         -- bumps on every mode change; an older sweep exits when it sees a newer generation
    Failed = 0,      -- objects or properties the executor refused in the current run
    Hooked = false,
}

local Move = { Humanoid = nil, Original = nil, Errors = 0 }

function Perf.write(object, property, value)
    object[property] = value
end

-- Writes a value and remembers the first original. Equal values are skipped, so nothing is saved needlessly.
function Perf.set(object, property, value)
    local current = object[property]
    if current == value then
        return
    end
    local saved = Perf.Saved[object]
    if saved == nil then
        saved = {}
        Perf.Saved[object] = saved
    end
    if saved[property] == nil then
        saved[property] = current
    end
    object[property] = value
end

-- Scales from the saved original, so applying twice (a sweep and DescendantAdded can both see an object) never compounds.
function Perf.scale(object, property, factor)
    local saved = Perf.Saved[object]
    local base = saved and saved[property]
    if base == nil then
        base = object[property]
    end
    Perf.set(object, property, base * factor)
end

function Perf.try(object, property, value)
    local ok = pcall(Perf.set, object, property, value)
    if not ok then
        Perf.Failed += 1
    end
    return ok
end

function Perf.applyObject(object, preset)
    if object:IsA("BasePart") then
        if object:IsA("Terrain") then
            return
        end
        if preset.noReflect then
            Perf.set(object, "Reflectance", 0)
        end
        if preset.flatMaterials then
            Perf.set(object, "Material", Enum.Material.SmoothPlastic)
        end
        if preset.fastMeshes and object:IsA("MeshPart") then
            Perf.set(object, "RenderFidelity", Enum.RenderFidelity.Performance)
        end
        return
    end
    if object:IsA("ParticleEmitter") then
        if preset.particles == "off" then
            Perf.set(object, "Enabled", false)
            Perf.set(object, "Lifetime", NumberRange.new(0))
        elseif preset.particles == "half" then
            Perf.scale(object, "Rate", 0.5)
        end
        return
    end
    if object:IsA("Trail") or object:IsA("Beam") or object:IsA("Smoke") or object:IsA("Fire") or object:IsA("Sparkles") then
        if preset.particles == "off" then
            Perf.set(object, "Enabled", false)
        end
        return
    end
    if object:IsA("Light") then
        if preset.lightsOff then
            Perf.set(object, "Enabled", false)
        end
        return
    end
    if object:IsA("Decal") then -- Texture inherits Decal
        if preset.hideDecals then
            Perf.set(object, "Transparency", 1)
        end
        return
    end
    if object:IsA("PostEffect") then
        if preset.post == "all" or (preset.post == "heavy" and not object:IsA("ColorCorrectionEffect")) then
            Perf.set(object, "Enabled", false)
        end
        return
    end
    if object:IsA("Atmosphere") then
        if preset.atmosphereOff then
            Perf.set(object, "Density", 0)
            Perf.set(object, "Haze", 0)
            Perf.set(object, "Glare", 0)
        end
        return
    end
    if object:IsA("Clouds") and preset.atmosphereOff then
        Perf.set(object, "Enabled", false)
    end
end

function Perf.applyGlobal(preset)
    local lighting = game:GetService("Lighting")
    if preset.shadowsOff then
        Perf.try(lighting, "GlobalShadows", false)
    end
    if preset.noReflect then
        Perf.try(lighting, "EnvironmentSpecularScale", 0)
    end
    local okRender, rendering = pcall(function() return settings().Rendering end)
    if okRender and rendering then
        Perf.try(rendering, "QualityLevel", Enum.QualityLevel[("Level%02d"):format(preset.level)])
    else
        Perf.Failed += 1
    end
    local terrain = Workspace:FindFirstChildOfClass("Terrain")
    if terrain then
        if preset.calmWater then
            Perf.try(terrain, "WaterWaveSize", 0)
            Perf.try(terrain, "WaterWaveSpeed", 0)
            if preset.noReflect then
                Perf.try(terrain, "WaterReflectance", 0)
            end
        end
        if preset.hideDecals then
            Perf.try(terrain, "Decoration", false)
        end
    end
end

-- Returns true, objects done, objects found; false when a newer request or Stop replaced this sweep.
function Perf.sweep(preset, gen)
    local pools = { game:GetService("Lighting"):GetDescendants(), Workspace:GetDescendants() }
    local total = #pools[1] + #pools[2]
    local limit = math.max(1, math.floor(tonumber(Config.Performance.MaxObjects) or 500000))
    local batch = math.max(50, math.floor(tonumber(Config.Performance.BatchSize) or 600))
    local done = 0
    for _, pool in ipairs(pools) do
        for index = 1, #pool do
            if done >= limit then
                break
            end
            if Perf.Gen ~= gen or Runner.Stopped then
                return false
            end
            local ok = pcall(Perf.applyObject, pool[index], preset)
            if not ok then
                Perf.Failed += 1
            end
            done += 1
            if done % batch == 0 then
                setStatus("Perf", ("applying: %d%%"):format(math.floor(done / total * 100)))
                task.wait()
            end
        end
    end
    return true, done, total
end

-- Writes every saved original back. Returns false when a newer request took over (that request restores the rest).
function Perf.restore(gen)
    local objects = {}
    for object in pairs(Perf.Saved) do
        objects[#objects + 1] = object
    end
    local batch = math.max(50, math.floor(tonumber(Config.Performance.BatchSize) or 600))
    for index = 1, #objects do
        if Perf.Gen ~= gen then
            return false
        end
        local object = objects[index]
        local saved = Perf.Saved[object]
        if saved then
            for property, original in pairs(saved) do
                pcall(Perf.write, object, property, original)
            end
            Perf.Saved[object] = nil
        end
        if index % batch == 0 then
            task.wait()
        end
    end
    return true
end

function Perf.hook()
    if Perf.Hooked then
        return
    end
    Perf.Hooked = true
    local function onAdded(object)
        local preset = Perf.Active
        if preset then
            local ok = pcall(Perf.applyObject, object, preset)
            if not ok then
                Perf.Failed += 1
            end
        end
    end
    table.insert(Runner.Connections, Workspace.DescendantAdded:Connect(onAdded))
    table.insert(Runner.Connections, game:GetService("Lighting").DescendantAdded:Connect(onAdded))
    table.insert(Runner.Connections, Workspace.DescendantRemoving:Connect(function(object)
        Perf.Saved[object] = nil
    end))
end

function Perf.setMode(mode)
    local preset = Perf.Presets[mode]
    if mode ~= "Off" and not preset then
        return
    end
    Config.Performance.Mode = mode
    Perf.Gen += 1
    local gen = Perf.Gen
    Perf.Active = nil
    setStatus("Perf", preset and ("starting " .. mode) or "restoring original values")
    task.spawn(function()
        if not Perf.restore(gen) then
            return
        end
        Perf.Failed = 0
        if not preset then
            setStatus("Perf", "off (original values restored)")
            return
        end
        if Runner.Stopped then
            return
        end
        Perf.hook()
        Perf.Active = preset
        Perf.applyGlobal(preset)
        local completed, done, total = Perf.sweep(preset, gen)
        if not completed then
            return
        end
        local changed = 0
        for _ in pairs(Perf.Saved) do
            changed += 1
        end
        local text = ("%s on: %d objects changed"):format(mode, changed)
        if done < total then
            text = text .. (" (scanned the first %d of %d)"):format(done, total)
        end
        if Perf.Failed > 0 then
            text = text .. (", %d refused by the executor"):format(Perf.Failed)
        end
        setStatus("Perf", text)
        note("performance: " .. text)
    end)
end

-- Close: write everything back. A re-executed copy of the script waits on env.ABS_PerfRestoring before it applies a saved mode.
function Perf.shutdown()
    Perf.Active = nil
    Perf.Gen += 1
    local gen = Perf.Gen
    env.ABS_PerfRestoring = true
    task.spawn(function()
        Perf.restore(gen)
        env.ABS_PerfRestoring = nil
    end)
end

function Move.release()
    local humanoid, original = Move.Humanoid, Move.Original
    Move.Humanoid, Move.Original = nil, nil
    if humanoid and original and humanoid.Parent then
        pcall(Perf.write, humanoid, "WalkSpeed", original)
    end
end

function Move.step()
    local cfg = Config.Move
    if Runner.Stopped or not cfg.Enabled then
        if Move.Humanoid then
            Move.release()
        end
        return
    end
    local character = LocalPlayer.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if humanoid ~= Move.Humanoid then
        Move.Humanoid, Move.Original = humanoid, nil
    end
    if not humanoid then
        return
    end
    local speed = tonumber(cfg.WalkSpeed)
    if not speed or speed ~= speed or speed < 1 or speed > 500 then
        return
    end
    local current = humanoid.WalkSpeed
    if Move.Original == nil then
        Move.Original = current
    end
    if current ~= speed then
        humanoid.WalkSpeed = speed
    end
end

----------------------------------------------------------------------
-- Feature runner (a step error is reported and retried; 10 in a row stops the feature)
----------------------------------------------------------------------
local Features = {
    Farm = { step = farmStep, keepAlive = true, stuckAfter = 3,
        interval = function()
            if Config.Farm.CycleMode then
                return math.min(Config.Farm.Interval, Config.Farm.FireGap)
            end
            return Config.Farm.Interval
        end,
        onError = function()
            -- the failing mob may not be a target yet (error while picking or moving), so blacklist the candidate too
            local bad = Farm.Target or Farm.Candidate
            if bad then
                Farm.Blacklist[bad] = os.clock() + 10
            end
            Farm.Candidate = nil
            clearTarget()
        end },
    Fuse = { step = fuseStep, interval = function() return Config.Fuse.Interval end },
    -- keepAlive: a step error backs off and retries instead of counting towards the 10-errors stop
    Hatch = { step = hatchStep, keepAlive = true, interval = function() return Config.Hatch.Interval end },
    Equip = { step = equipStep, interval = function() return Config.Equip.Interval end },
    -- minWait = 0: the loop runs once per frame; the token bucket in Click.step keeps the real rate
    Click = { step = Click.step, keepAlive = true, minWait = 0, interval = function() return 0 end },
    Trial = { step = trialStep, keepAlive = true, stuckAfter = 5,
        interval = function() return Config.Trial.Interval end,
        onError = function()
            Trial.Target, Trial.LastHp = nil, nil
        end },
}

local MAX_CONSECUTIVE_ERRORS = 10

local function stopFeature(name, reason)
    if Runner.Running[name] then
        Runner.Running[name] = false
        note(name .. " off" .. (reason and (": " .. reason) or ""))
    end
    setStatus(name, reason and ("stopped: " .. reason) or "off")
    syncToggles()
end

-- First traceback line after the message that carries a line number (shows where a step blew up).
local function firstFrame(text)
    local skippedMessage = false
    for line in tostring(text):gmatch("[^\n]+") do
        if not skippedMessage then
            skippedMessage = true
        elseif line:find(":%d+") then
            return line
        end
    end
    return nil
end

local function startFeature(name)
    local feature = Features[name]
    if name == "Farm" then
        resetFarm()
        Farm.Kills, Farm.Skipped = 0, 0
    elseif name == "Equip" then
        Equip.LastPlan, Equip.Stuck, Equip.Swaps = nil, 0, 0
    elseif name == "Click" then
        Click.reset()
    elseif name == "Trial" then
        resetTrial()
        Trial.Kills, Trial.Presses = 0, 0
    elseif name == "Hatch" then
        Hatch.Pending = false
        Hatch.NoYenUntil = 0
        Hatch.Opened = 0
        Hatch.ArrivedAt = 0
    end
    Runner.Running[name] = true
    Runner.Gen[name] = (Runner.Gen[name] or 0) + 1
    Runner.StepStart[name] = nil
    local firstGen = Runner.Gen[name]
    setStatus(name, "starting")
    syncToggles()

    local function runLoop(myGen)
        local errors = 0
        while Runner.Running[name] and Runner.Gen[name] == myGen and not Runner.Stopped do
            Runner.StepStart[name] = os.clock()
            local ok, result = xpcall(feature.step, function(err)
                return tostring(err) .. "\n" .. debug.traceback("", 2)
            end)
            if Runner.Gen[name] ~= myGen then
                return -- the supervisor replaced this loop while its step was hung; leave quietly
            end
            Runner.StepStart[name] = nil
            if not ok then
                errors += 1
                setStatus(name, "error: " .. tostring(result):match("^[^\n]*") .. "\n@ " .. tostring(firstFrame(result)))
                if feature.onError then
                    pcall(feature.onError)
                end
                if errors == 1 or errors % 20 == 0 then
                    warn(("[ABS] %s step error (x%d): %s"):format(name, errors, tostring(result)))
                end
                if feature.keepAlive then
                    -- the farm loop never switches itself off; it backs off and tries again
                    task.wait(math.min(errors * 0.25, 2))
                    continue
                end
                if errors >= MAX_CONSECUTIVE_ERRORS then
                    stopFeature(name, "too many errors: " .. tostring(result))
                    break
                end
            else
                errors = 0
                if type(result) == "string" then
                    stopFeature(name, result)
                    break
                end
            end
            task.wait(math.max(feature.interval(), feature.minWait or 0.05))
        end
    end

    task.spawn(runLoop, firstGen)

    -- Supervisor: a step that has not returned for stuckAfter seconds is hung (something it called
    -- yields and never resumes). Report where, bypass the game's CombatTargetRange calls, and start a
    -- fresh loop; the hung one exits on its own if it ever resumes.
    if feature.stuckAfter then
        task.spawn(function()
            local current = firstGen
            while Runner.Running[name] and Runner.Gen[name] == current and not Runner.Stopped do
                task.wait(0.5)
                local startedAt = Runner.StepStart[name]
                if startedAt and (os.clock() - startedAt) > feature.stuckAfter
                    and Runner.Running[name] and Runner.Gen[name] == current then
                    local stage = (name == "Farm") and Farm.Stage or "?"
                    warn(("[ABS] %s step hung for %.1fs in stage %q: restarting its loop%s"):format(
                        name, os.clock() - startedAt, tostring(stage),
                        Runner.SkipGameModules and "" or " and bypassing CombatTargetRange"))
                    Runner.SkipGameModules = true
                    current += 1
                    Runner.Gen[name] = current
                    Runner.StepStart[name] = nil
                    if name == "Farm" then
                        Farm.Target, Farm.Candidate = nil, nil
                    end
                    setStatus(name, ("hung in %s, loop restarted"):format(tostring(stage)))
                    task.spawn(runLoop, current)
                end
            end
        end)
    end
end

-- Filled in once Settings exists (below): remembers what the user chose, so the next execute can restore it.
local onUserToggle = function(name, running) end

local function toggleFeature(name)
    if Runner.Running[name] then
        stopFeature(name)
    else
        startFeature(name)
    end
    onUserToggle(name, Runner.Running[name] == true)
end

-- Handler shape: GameClient.lua ~6589: (success, message, data, actionName)
table.insert(Runner.Connections, ActionResult.OnClientEvent:Connect(function(success, message, data, kind)
    if kind == "StarOpen" then
        Hatch.Pending = false -- farm and other actions also answer here; only a star result frees the star
    end
    if kind == "StarOpen" and success == true and Runner.Webhook then
        Runner.Webhook.OnStarOpen(data)
    end
    if success == false and type(message) == "string" and message ~= "" then
        setStatus("Game", message)
        if Runner.Running.Farm and (os.clock() - Farm.LastServerNote) > 2 then
            Farm.LastServerNote = os.clock()
            farmLog(("server refused (%s): %s"):format(tostring(kind), message))
        end
    end
    if not Runner.Running.Hatch or kind ~= "StarOpen" then
        return
    end
    if success == true then
        Hatch.Opened += 1
        return
    end
    local code = type(data) == "table" and data.Code or nil
    -- Known codes first; any other code or message that mentions "yen" also counts as "no money" (heuristic: the
    -- exact code string for every money refusal is not in the dump). Money problems must never reach the stop check below.
    local noYen = code == "InsufficientYen" or code == "InsufficientEarnedYen"
        or tostring(code or ""):lower():find("yen", 1, true) ~= nil
        or tostring(message or ""):lower():find("yen", 1, true) ~= nil
    if noYen then
        -- stay on: pause the sends for NoYenRetry seconds and try again, so it resumes by itself once yen comes in
        Hatch.NoYenUntil = os.clock() + Config.Hatch.NoYenRetry
        setStatus("Hatch", "not enough yen, retrying (stays on)")
        return
    end
    if code ~= Hatch.LastRefusedCode then
        Hatch.LastRefusedCode = code
        note(("star refused with code=%s message=%s"):format(tostring(code), tostring(message)))
    end
    -- Inventory full: keep Auto Star enabled and let the normal retry loop continue.
end))

----------------------------------------------------------------------
-- UI toolkit (v11 hub): themed widgets, theme presets, background/banner images from links
-- Every colour comes from Theme[key]; bind() registers an instance property so applyTheme() can repaint it.
-- Image links: a direct .png/.jpg link is downloaded with the executor's request + writefile and shown through
-- getcustomasset; "rbxassetid://123" or a bare asset id is used as is. Roblox only shows images through
-- asset ids or local files, which is why a plain web link cannot be assigned to an ImageLabel directly.
----------------------------------------------------------------------
local HttpService = game:GetService("HttpService")

local IMAGE_DIR = "ABSHub"
local SETTINGS_PATH = IMAGE_DIR .. "/settings.json"
local MAX_IMAGE_BYTES = 8 * 1024 * 1024

local function rgb(r, g, b)
    return Color3.fromRGB(r, g, b)
end

local Presets = {
    { name = "Sakura",
      window = rgb(33, 21, 31), sidebar = rgb(43, 27, 41), panel = rgb(50, 32, 48), row = rgb(58, 38, 56),
      button = rgb(78, 50, 74), switchOff = rgb(96, 70, 92), accent = rgb(255, 125, 170), accent2 = rgb(255, 190, 215),
      text = rgb(255, 240, 246), dim = rgb(207, 168, 189), onAccent = rgb(48, 14, 30) },
    { name = "Lavender",
      window = rgb(26, 22, 40), sidebar = rgb(34, 28, 52), panel = rgb(41, 34, 62), row = rgb(48, 40, 72),
      button = rgb(66, 55, 98), switchOff = rgb(86, 76, 118), accent = rgb(172, 134, 255), accent2 = rgb(226, 178, 255),
      text = rgb(244, 240, 255), dim = rgb(176, 166, 208), onAccent = rgb(26, 14, 52) },
    { name = "Mint",
      window = rgb(18, 31, 30), sidebar = rgb(23, 40, 39), panel = rgb(28, 48, 46), row = rgb(33, 56, 54),
      button = rgb(45, 77, 74), switchOff = rgb(66, 98, 95), accent = rgb(94, 234, 190), accent2 = rgb(168, 255, 222),
      text = rgb(236, 255, 250), dim = rgb(154, 200, 190), onAccent = rgb(8, 38, 30) },
    { name = "Ocean",
      window = rgb(16, 25, 38), sidebar = rgb(21, 33, 50), panel = rgb(26, 40, 60), row = rgb(31, 47, 70),
      button = rgb(42, 66, 98), switchOff = rgb(62, 86, 118), accent = rgb(86, 180, 255), accent2 = rgb(150, 226, 255),
      text = rgb(236, 246, 255), dim = rgb(150, 176, 206), onAccent = rgb(8, 26, 48) },
    { name = "Peach",
      window = rgb(38, 26, 22), sidebar = rgb(49, 33, 28), panel = rgb(57, 39, 33), row = rgb(66, 45, 38),
      button = rgb(90, 62, 52), switchOff = rgb(110, 82, 72), accent = rgb(255, 160, 110), accent2 = rgb(255, 210, 150),
      text = rgb(255, 244, 236), dim = rgb(210, 178, 160), onAccent = rgb(52, 22, 8) },
    { name = "Midnight",
      window = rgb(14, 14, 18), sidebar = rgb(20, 20, 26), panel = rgb(26, 26, 33), row = rgb(32, 32, 40),
      button = rgb(46, 46, 58), switchOff = rgb(70, 70, 82), accent = rgb(46, 204, 87), accent2 = rgb(120, 240, 150),
      text = rgb(235, 235, 240), dim = rgb(150, 150, 160), onAccent = rgb(10, 10, 12) },
    -- v11.6 colours. Snow is the light (white) theme, Onyx is pure black, Crimson is red.
    { name = "Snow",
      window = rgb(244, 245, 249), sidebar = rgb(255, 255, 255), panel = rgb(236, 238, 244), row = rgb(255, 255, 255),
      button = rgb(226, 229, 238), switchOff = rgb(196, 200, 212), accent = rgb(10, 132, 255), accent2 = rgb(100, 210, 255),
      text = rgb(24, 26, 32), dim = rgb(104, 110, 126), onAccent = rgb(255, 255, 255) },
    { name = "Onyx",
      window = rgb(0, 0, 0), sidebar = rgb(10, 10, 12), panel = rgb(16, 16, 19), row = rgb(22, 22, 26),
      button = rgb(36, 36, 42), switchOff = rgb(58, 58, 66), accent = rgb(245, 245, 250), accent2 = rgb(160, 162, 175),
      text = rgb(245, 245, 248), dim = rgb(140, 142, 152), onAccent = rgb(8, 8, 10) },
    { name = "Crimson",
      window = rgb(28, 12, 14), sidebar = rgb(38, 16, 19), panel = rgb(46, 19, 23), row = rgb(56, 24, 29),
      button = rgb(84, 34, 41), switchOff = rgb(108, 52, 60), accent = rgb(255, 59, 69), accent2 = rgb(255, 125, 110),
      text = rgb(255, 238, 238), dim = rgb(214, 160, 164), onAccent = rgb(40, 6, 10) },
    { name = "Sunset",
      window = rgb(34, 20, 26), sidebar = rgb(46, 26, 32), panel = rgb(54, 31, 38), row = rgb(64, 37, 44),
      button = rgb(92, 52, 58), switchOff = rgb(114, 72, 78), accent = rgb(255, 106, 90), accent2 = rgb(255, 184, 92),
      text = rgb(255, 242, 236), dim = rgb(214, 170, 160), onAccent = rgb(52, 14, 10) },
    { name = "Graphite",
      window = rgb(28, 29, 33), sidebar = rgb(37, 38, 43), panel = rgb(45, 46, 52), row = rgb(54, 55, 62),
      button = rgb(72, 74, 84), switchOff = rgb(98, 100, 112), accent = rgb(142, 160, 255), accent2 = rgb(190, 200, 255),
      text = rgb(240, 241, 246), dim = rgb(160, 164, 178), onAccent = rgb(14, 16, 40) },
}

local function presetByName(name)
    for _, preset in ipairs(Presets) do
        if preset.name == name then
            return preset
        end
    end
    return nil
end

local Theme = {}
local function loadPreset(preset)
    for key, value in pairs(preset) do
        if key ~= "name" then
            Theme[key] = value
        end
    end
end

-- Saved between runs when the executor has readfile/writefile (file names are ours, only strings are stored).
local Settings = { theme = "Sakura", visibility = 0.55, bgUrl = "", bgFile = "", bannerUrl = "", bannerFile = "",
    antiAfk = true,           -- panel: Anti AFK on or off
    restoreSwitches = true,   -- panel: switch the saved Quick switches back on when the script is executed
    switches = {},            -- [feature] = true/false, what the user last chose for each Quick switch
    autoSave = true,          -- panel: write every change to this account's file; off = only "Save now" and "Save as" write
    profileSwitches = false,  -- panel: loading a profile also switches the Quick switches as that profile saved them
    profiles = {},            -- [name] = { at = os.time(), data = bundle }: the named profiles of this account
    -- v11.6 look. glass = how see-through the panels are (0 = solid, the old look); rounding and uiScale are multipliers.
    glass = 0.22, rounding = 1.0, uiScale = 1.0, glassEdge = true,
    accentOn = false, accentHue = 0.93, accentSat = 0.55, accentVal = 1.0, -- custom accent colour (HSV, each 0 to 1)
}
local STYLE_NUMBERS = {
    glass = { 0, 0.7 }, rounding = { 0.5, 1.6 }, uiScale = { 0.8, 1.25 },
    accentHue = { 0, 1 }, accentSat = { 0, 1 }, accentVal = { 0, 1 },
}
local STYLE_FLAGS = { "glassEdge", "accentOn" }
-- The Quick switches that are remembered between runs (same names as the Features table).
local QUICK_FEATURES = { Farm = true, Click = true, Trial = true, Equip = true, Fuse = true, Hatch = true }
local Persist = { dirty = false }
local Images = { bg = nil, banner = nil } -- asset strings currently shown
local UiRefs = {}                        -- ImageLabels created by buildPanel
Status.Images = "no image set"

-- Panel options that are saved between runs: [section] = { [key] = allowed types joined by "|" }.
-- Only fields the panel itself edits are listed; remotes, folder names and other source-derived values stay in code.
local PERSISTED = {
    Farm = { MobName = "string", Teleport = "boolean", FireGap = "number", HitCheck = "boolean",
        HitTimeout = "number", CycleMode = "boolean", CycleSeconds = "number" },
    Trial = { KillMobs = "boolean", PressButton = "boolean", UsePortal = "boolean", ButtonGap = "number" },
    Equip = { Interval = "number", TieByLevel = "boolean" },
    Click = { DelayMs = "number", CapAtGameLimit = "boolean", ShowPress = "boolean" },
    Fuse = { MaxMaterialsPerCall = "number", MaterialMaxRarity = "string", SkipShiny = "boolean", TargetUid = "string|number" },
    Hatch = { World = "number", GachaId = "string|number", Interval = "number", MoveToStar = "boolean" },
    Performance = { Mode = "string" },
    Move = { Enabled = "boolean", WalkSpeed = "number" },
}
-- Number limits match the panel sliders, so a hand-edited or corrupted file cannot load absurd values.
local PERSISTED_RANGES = {
    ["Farm.FireGap"] = { 0.1, 1 }, ["Farm.HitTimeout"] = { 2, 15 }, ["Farm.CycleSeconds"] = { 0.5, 5 },
    ["Trial.ButtonGap"] = { 0.5, 5 }, ["Equip.Interval"] = { 1, 10 }, ["Click.DelayMs"] = { 1, 50 },
    ["Fuse.MaxMaterialsPerCall"] = { 1, 1000 }, ["Hatch.Interval"] = { 0.2, 2 }, ["Hatch.World"] = { 1, 50 }, ["Move.WalkSpeed"] = { 1, 500 },
}

local function acceptSavedValue(section, key, kinds, value)
    local valueType = type(value)
    local allowed = false
    for kind in kinds:gmatch("[^|]+") do
        if valueType == kind then
            allowed = true
        end
    end
    if not allowed then
        return false
    end
    if valueType == "number" then
        if value ~= value or math.abs(value) == math.huge then
            return false
        end
        local range = PERSISTED_RANGES[section .. "." .. key]
        if range and (value < range[1] or value > range[2]) then
            return false
        end
    elseif valueType == "string" then
        if #value > 200 then
            return false
        end
        if key == "Mode" and not (value == "Off" or Perf.Presets[value] ~= nil) then
            return false
        end
        if key == "MaterialMaxRarity" and RarityRank[value] == nil then
            return false
        end
    end
    return true
end

local function applySavedConfig(saved)
    for section, fields in pairs(PERSISTED) do
        local savedSection = saved[section]
        if type(savedSection) == "table" and type(Config[section]) == "table" then
            for key, kinds in pairs(fields) do
                local value = savedSection[key]
                if value ~= nil and acceptSavedValue(section, key, kinds, value) then
                    Config[section][key] = value
                end
            end
        end
    end
end

local function snapshotConfig()
    local out = {}
    for section, fields in pairs(PERSISTED) do
        local copy = {}
        for key in pairs(fields) do
            local value = Config[section][key]
            if value ~= nil then
                copy[key] = value
            end
        end
        out[section] = copy
    end
    return out
end

local function fileApiReady()
    return type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
end

local function ensureImageDir()
    if type(isfolder) == "function" and type(makefolder) == "function" then
        local ok, exists = pcall(isfolder, IMAGE_DIR)
        if ok and not exists then
            pcall(makefolder, IMAGE_DIR)
        end
    end
end

----------------------------------------------------------------------
-- Saving: one file per Roblox account, so two accounts on one PC keep separate settings.
--   ABSHub/accounts/<UserId>.json      this account's settings plus its named profiles
--   ABSHub/accounts/<UserId>.json.bak  that file as it was before the first save of this session
--   ABSHub/settings.json               (older versions) only read, once, by an account that has no file yet; never changed
-- A "bundle" is what a profile holds: theme, background and banner links, Anti AFK, the Quick switch memory and every panel
-- option listed in PERSISTED. Every bundle that comes from disk, from another account or from a pasted code goes through
-- Profiles.read, which keeps only known keys with valid types and ranges.
-- UNKNOWN until it runs: whether this executor's writefile accepts a second folder level (ABSHub/accounts/...).
-- The status line under "Saving and profiles" reports a failed write.
-- One table on purpose: the main chunk is close to Luau's limit of 200 local variables.
----------------------------------------------------------------------
local Profiles = {
    Dir = IMAGE_DIR .. "/accounts",
    MaxProfiles = 20,
    MaxNameLength = 40,
    MaxCodeLength = 60000,
    MaxFileBytes = 2000000,
    Refreshers = {},     -- re-run after a bundle is loaded: switch positions, slider values, text boxes, the profile list
    BackedUp = false,    -- the .bak copy is made once per session, before the first write
    Unsaved = false,
    JustWrote = 0,       -- os.clock() of the last write (a click that writes and then calls saveSettings is not "unsaved")
    Source = "defaults (no saved file yet)",
    Boot = nil,          -- bundle as loaded at the start of this session ("Revert session")
    Defaults = nil,      -- bundle of the script's own defaults ("Reset defaults")
    afterLoad = nil,     -- assigned by buildPanel: repaints the theme, images and every row after a load
}
Status.Save = "not saved yet"

function Profiles.id()
    return tostring(math.floor(tonumber(LocalPlayer.UserId) or 0))
end

function Profiles.path(id)
    return ("%s/%s.json"):format(Profiles.Dir, id or Profiles.id())
end

function Profiles.ensureDirs()
    if type(isfolder) == "function" and type(makefolder) == "function" then
        for _, dir in ipairs({ IMAGE_DIR, Profiles.Dir }) do
            local ok, exists = pcall(isfolder, dir)
            if ok and not exists then
                pcall(makefolder, dir)
            end
        end
    end
end

function Profiles.export()
    local switches = {}
    for name in pairs(QUICK_FEATURES) do
        if type(Settings.switches[name]) == "boolean" then
            switches[name] = Settings.switches[name]
        end
    end
    return {
        theme = Settings.theme,
        visibility = Settings.visibility,
        antiAfk = Settings.antiAfk,
        restoreSwitches = Settings.restoreSwitches,
        switches = switches,
        bgUrl = Settings.bgUrl, bannerUrl = Settings.bannerUrl,
        bgFile = Settings.bgFile, bannerFile = Settings.bannerFile,
        glass = Settings.glass, rounding = Settings.rounding, uiScale = Settings.uiScale, glassEdge = Settings.glassEdge,
        accentOn = Settings.accentOn, accentHue = Settings.accentHue, accentSat = Settings.accentSat, accentVal = Settings.accentVal,
        config = snapshotConfig(),
    }
end

-- Taken now, before any file is read, so it holds the script's own defaults.
Profiles.Defaults = Profiles.export()

function Profiles.serialize()
    local out = Profiles.export()
    out.version = 2
    out.userId = LocalPlayer.UserId
    out.name = LocalPlayer.Name
    out.savedAt = os.time()
    out.autoSave = Settings.autoSave
    out.profileSwitches = Settings.profileSwitches
    out.profiles = Settings.profiles
    out.webhook = Runner.Webhook and Runner.Webhook.Export() or nil -- account file only, never in export()
    return out
end

function Profiles.write()
    if not fileApiReady() then
        setStatus("Save", "this executor has no file functions, nothing can be saved")
        return false
    end
    Profiles.ensureDirs()
    local path = Profiles.path()
    if not Profiles.BackedUp then
        pcall(function()
            if isfile(path) then
                writefile(path .. ".bak", readfile(path))
            end
        end)
        Profiles.BackedUp = true
    end
    local ok, err = pcall(function()
        writefile(path, HttpService:JSONEncode(Profiles.serialize()))
    end)
    Profiles.JustWrote = os.clock()
    if not ok then
        setStatus("Save", "save failed: " .. tostring(err))
        return false
    end
    Profiles.Unsaved = false
    setStatus("Save", ("saved %s for @%s"):format(os.date("%H:%M:%S"), LocalPlayer.Name))
    return true
end

-- Called after every panel change. With Auto-save off it only remembers that something is unsaved.
local function saveSettings()
    if Settings.autoSave then
        Profiles.write()
    elseif os.clock() - Profiles.JustWrote > 0.3 then
        Profiles.Unsaved = true
        setStatus("Save", "unsaved changes (Auto-save is off): press Save now")
    end
end

-- Only a click on a Quick switch (or its Settings twin) changes what is remembered. A feature that stops by
-- itself, or the script closing, does not, so the next execute still restores what the user wanted.
onUserToggle = function(name, running)
    if QUICK_FEATURES[name] then
        Settings.switches[name] = running
        saveSettings()
    end
end

-- A saved file path is only trusted when it points inside our own folder.
local function safeImagePath(path)
    return type(path) == "string"
        and path:sub(1, #IMAGE_DIR + 1) == IMAGE_DIR .. "/"
        and not path:find("..", 1, true)
end

function Profiles.readConfig(saved)
    local out = {}
    if type(saved) ~= "table" then
        return out
    end
    for section, fields in pairs(PERSISTED) do
        local savedSection = saved[section]
        if type(savedSection) == "table" then
            local copy = {}
            for key, kinds in pairs(fields) do
                local value = savedSection[key]
                if value ~= nil and acceptSavedValue(section, key, kinds, value) then
                    copy[key] = value
                end
            end
            out[section] = copy
        end
    end
    return out
end

-- Returns a clean bundle, or nil when data is not a table. Unknown keys and invalid values are dropped.
function Profiles.read(data)
    if type(data) ~= "table" then
        return nil
    end
    local bundle = {}
    if type(data.theme) == "string" and presetByName(data.theme) then
        bundle.theme = data.theme
    end
    if type(data.visibility) == "number" and data.visibility == data.visibility then
        bundle.visibility = math.clamp(data.visibility, 0.1, 0.9)
    end
    for _, key in ipairs({ "antiAfk", "restoreSwitches" }) do
        if type(data[key]) == "boolean" then
            bundle[key] = data[key]
        end
    end
    for key, range in pairs(STYLE_NUMBERS) do
        if type(data[key]) == "number" and data[key] == data[key] then
            bundle[key] = math.clamp(data[key], range[1], range[2])
        end
    end
    for _, key in ipairs(STYLE_FLAGS) do
        if type(data[key]) == "boolean" then
            bundle[key] = data[key]
        end
    end
    if type(data.switches) == "table" then
        local switches = {}
        for name in pairs(QUICK_FEATURES) do
            if type(data.switches[name]) == "boolean" then
                switches[name] = data.switches[name]
            end
        end
        bundle.switches = switches
    end
    for _, key in ipairs({ "bgUrl", "bannerUrl" }) do
        if type(data[key]) == "string" and #data[key] < 2000 then
            bundle[key] = data[key]
        end
    end
    for _, key in ipairs({ "bgFile", "bannerFile" }) do
        local path = data[key]
        if path == "" or (safeImagePath(path) and #path < 300 and (path:match("%.png$") or path:match("%.jpg$"))) then
            bundle[key] = path
        end
    end
    if type(data.config) == "table" then
        bundle.config = Profiles.readConfig(data.config)
    end
    return bundle
end

function Profiles.readProfiles(raw)
    local out = {}
    if type(raw) ~= "table" then
        return out
    end
    local count = 0
    for name, entry in pairs(raw) do
        if count >= Profiles.MaxProfiles then
            break
        end
        if type(name) == "string" and #name >= 1 and #name <= Profiles.MaxNameLength and type(entry) == "table" then
            local bundle = Profiles.read(entry.data)
            if bundle then
                out[name] = { at = math.floor(tonumber(entry.at) or 0), data = bundle }
                count += 1
            end
        end
    end
    return out
end

function Profiles.readFile(path)
    if not fileApiReady() then
        return nil
    end
    local ok, data = pcall(function()
        if not isfile(path) then
            return nil
        end
        local text = readfile(path)
        if type(text) ~= "string" or #text > Profiles.MaxFileBytes then
            return nil
        end
        return HttpService:JSONDecode(text)
    end)
    if ok and type(data) == "table" then
        return data
    end
    return nil
end

-- Puts a bundle into Settings and Config. switchMode: nil = ignore the Quick switch memory, "store" = remember it for the
-- next execute, "live" = remember it and switch the running features on or off to match.
function Profiles.apply(bundle, switchMode)
    for _, key in ipairs({ "theme", "visibility", "antiAfk", "restoreSwitches", "bgUrl", "bannerUrl", "bgFile", "bannerFile",
        "glass", "rounding", "uiScale", "glassEdge", "accentOn", "accentHue", "accentSat", "accentVal" }) do
        if bundle[key] ~= nil then
            Settings[key] = bundle[key]
        end
    end
    if bundle.config then
        applySavedConfig(bundle.config)
    end
    if bundle.switches and switchMode then
        for name in pairs(QUICK_FEATURES) do
            local want = bundle.switches[name]
            if type(want) == "boolean" then
                Settings.switches[name] = want
                if switchMode == "live" and Features[name] then
                    if want and not Runner.Running[name] then
                        startFeature(name)
                    elseif not want and Runner.Running[name] then
                        stopFeature(name)
                    end
                end
            end
        end
    end
end

-- Every persisted option back to the script default (nil included), so a profile that left an option unset really unsets it.
function Profiles.resetConfig()
    local defaults = Profiles.Defaults.config
    for section, fields in pairs(PERSISTED) do
        for key in pairs(fields) do
            Config[section][key] = defaults[section] and defaults[section][key]
        end
    end
end

-- A load the user asked for (profile, code, other account, revert, defaults): replaces the options, refreshes the panel, saves.
function Profiles.load(bundle, label)
    if type(bundle) ~= "table" then
        setStatus("Save", "nothing to load")
        return false
    end
    local perfBefore = Config.Performance.Mode
    Profiles.resetConfig()
    Profiles.apply(bundle, Settings.profileSwitches and "live" or nil)
    resetFarm()
    if Config.Performance.Mode ~= perfBefore then
        Perf.setMode(Config.Performance.Mode)
    end
    if Profiles.afterLoad then
        local ok, err = pcall(Profiles.afterLoad)
        if not ok then
            warn("[ABS] could not refresh the panel after loading: " .. tostring(err))
        end
    end
    setStatus("Save", "loaded " .. tostring(label))
    saveSettings()
    return true
end

function Profiles.names()
    local names = {}
    for name in pairs(Settings.profiles) do
        names[#names + 1] = name
    end
    table.sort(names)
    return names
end

function Profiles.cleanName(text)
    local cleaned = (tostring(text or ""):gsub("%c", " "))
    cleaned = cleaned:match("^%s*(.-)%s*$")
    if #cleaned < 1 or #cleaned > Profiles.MaxNameLength then
        return nil
    end
    return cleaned
end

-- Returns the cleaned name, or nil plus a reason.
function Profiles.saveAs(text)
    local name = Profiles.cleanName(text)
    if not name then
        return nil, "type a profile name first (1 to 40 characters)"
    end
    local count = 0
    for _ in pairs(Settings.profiles) do
        count += 1
    end
    if Settings.profiles[name] == nil and count >= Profiles.MaxProfiles then
        return nil, ("profile limit reached (%d): delete one first"):format(Profiles.MaxProfiles)
    end
    Settings.profiles[name] = { at = os.time(), data = Profiles.export() }
    if Profiles.write() then
        setStatus("Save", ("profile %q saved"):format(name))
    end
    return name
end

function Profiles.loadNamed(text)
    local name = Profiles.cleanName(text)
    local entry = name and Settings.profiles[name]
    if not entry then
        return false, "no saved profile with that name"
    end
    return Profiles.load(entry.data, ("profile %q"):format(name))
end

function Profiles.delete(name)
    if Settings.profiles[name] == nil then
        return
    end
    Settings.profiles[name] = nil
    Profiles.write()
    setStatus("Save", ("profile %q deleted"):format(name))
end

function Profiles.exportCode()
    return HttpService:JSONEncode({ kind = "ABSHubSettings", version = 2, data = Profiles.export() })
end

function Profiles.importCode(text)
    text = tostring(text or "")
    if #text < 2 then
        return false, "paste a settings code first"
    end
    if #text > Profiles.MaxCodeLength then
        return false, "that code is too long"
    end
    local ok, decoded = pcall(HttpService.JSONDecode, HttpService, text)
    if not ok or type(decoded) ~= "table" or decoded.kind ~= "ABSHubSettings" then
        return false, "that is not a settings code from this hub"
    end
    local bundle = Profiles.read(decoded.data)
    if not bundle then
        return false, "that code holds no settings"
    end
    return Profiles.load(bundle, "a pasted code")
end

-- Loads another account's saved settings from this PC and copies its named profiles that do not exist here yet.
function Profiles.importAccount(text)
    local id = tostring(text or ""):match("^%s*(%-?%d+)%s*$")
    if not id or #id > 20 then
        return false, "type the numeric UserId of the other account"
    end
    if id == Profiles.id() then
        return false, "that is this account"
    end
    local data = Profiles.readFile(Profiles.path(id))
    local bundle = data and Profiles.read(data)
    if not bundle then
        return false, "no saved settings for that UserId on this PC"
    end
    local total, copied = 0, 0
    for _ in pairs(Settings.profiles) do
        total += 1
    end
    for name, entry in pairs(Profiles.readProfiles(data.profiles)) do
        if Settings.profiles[name] == nil and total < Profiles.MaxProfiles then
            Settings.profiles[name] = entry
            total += 1
            copied += 1
        end
    end
    return Profiles.load(bundle, ("account %s (%d profiles copied)"):format(id, copied))
end

-- Startup: this account's file, else the old shared file (read only), else the defaults.
local function loadSettings()
    local data = Profiles.readFile(Profiles.path())
    Profiles.Source = "this account's file"
    if data == nil then
        data = Profiles.readFile(SETTINGS_PATH)
        Profiles.Source = data and "the old shared file (copied for this account)" or "defaults (no saved file yet)"
    end
    if data then
        local bundle = Profiles.read(data)
        if bundle then
            Profiles.apply(bundle, "store")
        end
        if type(data.autoSave) == "boolean" then
            Settings.autoSave = data.autoSave
        end
        if type(data.profileSwitches) == "boolean" then
            Settings.profileSwitches = data.profileSwitches
        end
        Settings.profiles = Profiles.readProfiles(data.profiles)
        if Runner.Webhook then
            Runner.Webhook.Restore(data.webhook)
        end
    end
    Profiles.Boot = Profiles.export()
    setStatus("Save", "loaded from " .. Profiles.Source)
end

-- Preset first, then the custom accent colour on top when it is switched on.
local function loadTheme()
    loadPreset(presetByName(Settings.theme) or Presets[1])
    if Settings.accentOn then
        local accent = Color3.fromHSV(Settings.accentHue, Settings.accentSat, Settings.accentVal)
        Theme.accent = accent
        -- the second colour is a lighter step of the first, so a black accent gives a dark grey, not white
        Theme.accent2 = Color3.fromHSV(Settings.accentHue, Settings.accentSat * 0.45, math.min(1, Settings.accentVal + 0.35))
        local brightness = 0.299 * accent.R + 0.587 * accent.G + 0.114 * accent.B
        Theme.onAccent = brightness > 0.6 and Color3.fromRGB(16, 16, 20) or Color3.new(1, 1, 1)
    end
end

-- Theme binding -------------------------------------------------------
local Corners = setmetatable({}, { __mode = "k" })    -- [UICorner] = base radius in pixels (scaled by Settings.rounding)
local Bound = setmetatable({}, { __mode = "k" })      -- [instance] = { Property = themeKey }
local Cards = setmetatable({}, { __mode = "k" })      -- [instance] = BackgroundTransparency while a background image is shown
local Gradients = setmetatable({}, { __mode = "k" })  -- [UIGradient] = true (accent -> accent2)
local Restylers = {}                                  -- functions re-run after every repaint (state-dependent colours)

local function bind(instance, property, key)
    local map = Bound[instance]
    if not map then
        map = {}
        Bound[instance] = map
    end
    map[property] = key
    instance[property] = Theme[key]
    return instance
end

-- Panels are see-through by Settings.glass; with a background image they keep their own (image) transparency.
local function cardAlpha(whenImage)
    if Images.bg ~= nil then
        return whenImage
    end
    return Settings.glass
end

-- Radii of 8 and up follow the roundness setting; smaller ones (switch knobs) stay round.
local function roundedRadius(base)
    if base < 8 then
        return base
    end
    return math.floor(math.clamp(base * Settings.rounding, 0, 30) + 0.5)
end

local function card(instance, whenImage)
    Cards[instance] = whenImage
    instance.BackgroundTransparency = cardAlpha(whenImage)
end

local function trackGradient(parent, rotation)
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new(Theme.accent, Theme.accent2)
    gradient.Rotation = rotation or 0
    gradient.Parent = parent
    Gradients[gradient] = true
    return gradient
end

local function gradientFill(instance, rotation)
    instance.BackgroundColor3 = Color3.new(1, 1, 1)
    return trackGradient(instance, rotation)
end

local function applyTheme()
    for instance, map in pairs(Bound) do
        for property, key in pairs(map) do
            pcall(function() instance[property] = Theme[key] end)
        end
    end
    for instance, whenImage in pairs(Cards) do
        pcall(function() instance.BackgroundTransparency = cardAlpha(whenImage) end)
    end
    for cornerObject, base in pairs(Corners) do
        pcall(function() cornerObject.CornerRadius = UDim.new(0, roundedRadius(base)) end)
    end
    for gradient in pairs(Gradients) do
        pcall(function() gradient.Color = ColorSequence.new(Theme.accent, Theme.accent2) end)
    end
    for _, restyle in ipairs(Restylers) do
        pcall(restyle)
    end
end

local function setPreset(name)
    local preset = presetByName(name)
    if not preset then
        return
    end
    Settings.theme = name
    loadTheme()
    applyTheme()
    saveSettings()
end

-- Images ----------------------------------------------------------------
local function applyImages()
    local bg, banner = UiRefs.bg, UiRefs.banner
    if bg then
        bg.Image = Images.bg or ""
        bg.Visible = Images.bg ~= nil
        bg.ImageTransparency = 1 - Settings.visibility
    end
    if banner then
        banner.Image = Images.banner or ""
        banner.Visible = Images.banner ~= nil
    end
    if UiRefs.bannerTexts then
        for _, label in ipairs(UiRefs.bannerTexts) do
            label.Visible = Images.banner == nil
        end
    end
end

local function imageExtension(body)
    if body:sub(1, 4) == "\137PNG" then
        return "png"
    end
    if body:sub(1, 3) == "\255\216\255" then
        return "jpg"
    end
    return nil
end

local function checksum(body)
    local hash = 2166136261
    for index = 1, math.min(#body, 4096) do
        hash = bit32.bxor(hash, string.byte(body, index))
        hash = (hash * 16777619) % 4294967296
    end
    return ("%08x_%d"):format(hash, #body)
end

local function httpGet(url)
    local requestFn = (syn and syn.request) or request or http_request or (http and http.request)
    if type(requestFn) ~= "function" then
        return nil, "no request function"
    end
    local ok, response = pcall(requestFn, { Url = url, Method = "GET" })
    if not ok or type(response) ~= "table" then
        return nil, "download failed"
    end
    if response.StatusCode ~= 200 then
        return nil, "http " .. tostring(response.StatusCode)
    end
    return response.Body
end

----------------------------------------------------------------------
-- Discord webhook: posts to a channel when a Secret or Secret Shiny fighter is hatched.
-- Source of the hatch result: ActionResult(success, message, data, "StarOpen") with data = list of fighters
-- ({ UID, Name, Rarity, Shiny, ... }, GameClient.lua ~3340 reads data[1].UID); the same list is played by GachaRollVisual,
-- which reads .Name, .Rarity and .Shiny. Other ways of getting a fighter (codes, gifts, rifts) are not covered.
-- Everything sits in one do-block and is reached as Runner.Webhook, so the file's top-level local count stays as it was.
----------------------------------------------------------------------
do
    local Webhook = { Seen = {}, SeenCount = 0, Queue = {}, Busy = false, Avatar = nil, Sent = 0, Failed = 0, MaxMessage = 300 }
    Runner.Webhook = Webhook
    Status.Webhook = "off"

    local ALLOWED_HOSTS = { ["discord.com"] = true, ["canary.discord.com"] = true, ["ptb.discord.com"] = true, ["discordapp.com"] = true }

    -- Pure: the trimmed URL when it is a Discord webhook URL (no query string), else nil.
    function Webhook.CleanUrl(text)
        local url = tostring(text or ""):match("^%s*(.-)%s*$")
        if #url > 200 then
            return nil
        end
        local host = url:match("^https://([%w%.]+)/api/webhooks/%d+/[%w_%-]+$")
            or url:match("^https://([%w%.]+)/api/v%d+/webhooks/%d+/[%w_%-]+$")
        if host and ALLOWED_HOSTS[host:lower()] then
            return url
        end
        return nil
    end

    -- Pure: the URL with its token hidden, for showing it on screen.
    function Webhook.Mask(url)
        return (url:gsub("/[%w_%-]+$", "/********"))
    end

    -- Pure: replaces {name} with fields[name]; an unknown name stays as typed.
    function Webhook.Render(template, fields)
        return (tostring(template):gsub("{(%w+)}", function(key)
            local value = fields[key:lower()]
            if value == nil then
                return nil
            end
            return tostring(value)
        end))
    end

    function Webhook.Fields(item, shiny)
        return {
            user = LocalPlayer.Name,
            display = LocalPlayer.DisplayName,
            userid = LocalPlayer.UserId,
            fighter = tostring(item.Name or "?"),
            rarity = tostring(item.Rarity or "Secret"),
            shiny = shiny and "Shiny" or "",
            type = shiny and "Secret Shiny" or "Secret",
            world = tostring(LocalPlayer:GetAttribute("CurrentWorld") or "?"),
        }
    end

    local function requestFunction()
        return (syn and syn.request) or request or http_request or (http and http.request)
    end

    -- Headshot image URL of the local player. Roblox's thumbnail API first; if it does not answer in time, its redirecting
    -- headshot endpoint (not verified here: Discord has to follow the redirect itself).
    function Webhook.AvatarUrl()
        if Webhook.Avatar then
            return Webhook.Avatar
        end
        local id = LocalPlayer.UserId
        local body = httpGet(("https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds=%d&size=150x150&format=Png&isCircular=false"):format(id))
        if body then
            local ok, decoded = pcall(HttpService.JSONDecode, HttpService, body)
            local entry = ok and type(decoded) == "table" and type(decoded.data) == "table" and decoded.data[1] or nil
            if type(entry) == "table" and entry.state == "Completed" and type(entry.imageUrl) == "string" and entry.imageUrl:match("^https://") then
                Webhook.Avatar = entry.imageUrl
                return entry.imageUrl
            end
        end
        return ("https://www.roblox.com/headshot-thumbnail/image?userId=%d&width=150&height=150&format=png"):format(id)
    end

    function Webhook.Payload(item, shiny)
        local info = Webhook.Fields(item, shiny)
        local template = shiny and Config.Webhook.ShinyMessage or Config.Webhook.SecretMessage
        local avatar = Webhook.AvatarUrl()
        return {
            username = "Kawaii Hub",
            allowed_mentions = { parse = {} }, -- the editable message can never ping anyone
            embeds = { {
                title = info.type,
                description = Webhook.Render(template, info):sub(1, 1500),
                color = shiny and 0xFFE700 or 0xFF7DAA, -- shiny gold is the game's own colour for a shiny Secret frame
                author = { name = (info.display .. " (@" .. info.user .. ")"):sub(1, 250), icon_url = avatar },
                thumbnail = { url = avatar },
                fields = {
                    { name = "Fighter", value = info.fighter:sub(1, 200), inline = true },
                    { name = "Type", value = info.type, inline = true },
                    { name = "World", value = info.world:sub(1, 100), inline = true },
                },
                footer = { text = "Kawaii Hub" },
                timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
            } },
        }
    end

    -- Returns true plus the HTTP status, or false plus a reason. Runs on a worker thread.
    function Webhook.Post(url, payload)
        local send = requestFunction()
        if type(send) ~= "function" then
            return false, "this executor has no request function"
        end
        local okEncode, body = pcall(HttpService.JSONEncode, HttpService, payload)
        if not okEncode then
            return false, "could not encode the message"
        end
        local retries = math.max(math.floor(tonumber(Config.Webhook.MaxRetries) or 0), 0)
        for attempt = 0, retries do
            local ok, response = pcall(send, { Url = url, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = body })
            if not ok or type(response) ~= "table" then
                return false, "request failed: " .. tostring(response)
            end
            local code = tonumber(response.StatusCode)
            if code and code >= 200 and code < 300 then
                return true, code
            end
            if code == 429 and attempt < retries then
                local wait = 1
                if type(response.Headers) == "table" then
                    for key, value in pairs(response.Headers) do
                        if tostring(key):lower() == "retry-after" and tonumber(value) then
                            wait = tonumber(value)
                        end
                    end
                end
                task.wait(math.clamp(wait, 0.5, 10))
            elseif code == 404 then
                return false, "HTTP 404: the webhook was deleted or the URL is wrong"
            elseif code == 429 then
                return false, "HTTP 429: Discord is rate limiting this webhook"
            else
                return false, ("Discord answered HTTP %s"):format(tostring(code or "?"))
            end
        end
        return false, "rate limited"
    end

    -- Jobs are posted one at a time, MinGap seconds apart, so a x10 hatch with several Secrets cannot flood the channel.
    function Webhook.Enqueue(item, shiny, isTest)
        table.insert(Webhook.Queue, { item = item, shiny = shiny, test = isTest })
        if #Webhook.Queue > 20 then
            table.remove(Webhook.Queue, 1)
        end
        if Webhook.Busy then
            return
        end
        Webhook.Busy = true
        task.spawn(function()
            while #Webhook.Queue > 0 and not Runner.Stopped do
                local job = table.remove(Webhook.Queue, 1)
                local ok, err = pcall(function()
                    local url = Webhook.CleanUrl(Config.Webhook.Url)
                    if not url then
                        setStatus("Webhook", "no valid webhook URL, the message was not sent")
                        return
                    end
                    setStatus("Webhook", "sending...")
                    local sent, info = Webhook.Post(url, Webhook.Payload(job.item, job.shiny))
                    if sent then
                        Webhook.Sent += 1
                        setStatus("Webhook", ("%s sent at %s (HTTP %s), %d sent in total"):format(
                            job.test and "test" or tostring(job.item.Name), os.date("%H:%M:%S"), tostring(info), Webhook.Sent))
                    else
                        Webhook.Failed += 1
                        setStatus("Webhook", "failed: " .. tostring(info))
                    end
                end)
                if not ok then
                    Webhook.Failed += 1
                    setStatus("Webhook", "error: " .. tostring(err))
                end
                task.wait(math.max(tonumber(Config.Webhook.MinGap) or 1, 0.2))
            end
            Webhook.Busy = false
        end)
    end

    -- Called for every successful StarOpen answer. Never yields, never throws.
    function Webhook.OnStarOpen(data)
        local cfg = Config.Webhook
        if not cfg.Enabled or type(data) ~= "table" then
            return
        end
        pcall(function()
            for index = 1, math.min(#data, 100) do
                local item = data[index]
                if type(item) == "table" and item.Rarity == "Secret" then
                    local shiny = item.Shiny == true
                    local wanted = shiny and cfg.NotifyShiny or (not shiny and cfg.NotifySecret)
                    local uid = item.UID
                    if wanted and (uid == nil or not Webhook.Seen[uid]) then
                        if uid ~= nil then
                            if Webhook.SeenCount >= 500 then
                                Webhook.Seen, Webhook.SeenCount = {}, 0
                            end
                            Webhook.Seen[uid] = true
                            Webhook.SeenCount += 1
                        end
                        Webhook.Enqueue(item, shiny, false)
                    end
                end
            end
        end)
    end

    -- The test button sends the real message with a made-up fighter, even while the master switch is off.
    function Webhook.Test(shiny)
        if not Webhook.CleanUrl(Config.Webhook.Url) then
            setStatus("Webhook", "paste a Discord webhook URL first (https://discord.com/api/webhooks/<id>/<token>)")
            return
        end
        Webhook.Enqueue({ Name = "Test Fighter", Rarity = "Secret", Shiny = shiny }, shiny, true)
    end

    function Webhook.Export()
        local cfg = Config.Webhook
        return { enabled = cfg.Enabled, url = cfg.Url, notifySecret = cfg.NotifySecret, notifyShiny = cfg.NotifyShiny,
            secretMessage = cfg.SecretMessage, shinyMessage = cfg.ShinyMessage }
    end

    function Webhook.Restore(saved)
        if type(saved) ~= "table" then
            return
        end
        local cfg = Config.Webhook
        if type(saved.enabled) == "boolean" then cfg.Enabled = saved.enabled end
        if type(saved.notifySecret) == "boolean" then cfg.NotifySecret = saved.notifySecret end
        if type(saved.notifyShiny) == "boolean" then cfg.NotifyShiny = saved.notifyShiny end
        if type(saved.url) == "string" then cfg.Url = Webhook.CleanUrl(saved.url) or "" end
        if type(saved.secretMessage) == "string" and #saved.secretMessage <= Webhook.MaxMessage then cfg.SecretMessage = saved.secretMessage end
        if type(saved.shinyMessage) == "string" and #saved.shinyMessage <= Webhook.MaxMessage then cfg.ShinyMessage = saved.shinyMessage end
    end
end

-- Runs on a worker thread: no Instance access here. Returns { asset = "..." } or { file = "ABSHub/..." }, or nil + reason.
local function resolveSource(slot, input)
    input = tostring(input or ""):match("^%s*(.-)%s*$")
    if input == "" then
        return nil, "paste a link first"
    end
    if input:match("^%d+$") then
        return { asset = "rbxassetid://" .. input }
    end
    if input:match("^rbxassetid://%d+$") then
        return { asset = input }
    end
    if not input:match("^https?://") then
        return nil, "not a link, an asset id or rbxassetid://"
    end
    if type(writefile) ~= "function" or type(getcustomasset) ~= "function" then
        return nil, "this executor has no writefile/getcustomasset, use an rbxassetid instead"
    end
    local body, why = httpGet(input)
    if not body then
        return nil, why
    end
    if type(body) ~= "string" or #body < 16 then
        return nil, "empty answer from the link"
    end
    if #body > MAX_IMAGE_BYTES then
        return nil, "file is bigger than 8 MB"
    end
    local extension = imageExtension(body)
    if not extension then
        return nil, "the link is not a direct png or jpg file"
    end
    ensureImageDir()
    local path = ("%s/%s_%s.%s"):format(IMAGE_DIR, slot, checksum(body), extension)
    local okWrite, errWrite = pcall(writefile, path, body)
    if not okWrite then
        return nil, "writefile failed: " .. tostring(errWrite)
    end
    return { file = path }
end

-- Runs on the main thread (Heartbeat queue or buildPanel): touches the GUI.
local function commitImage(slot, source)
    local asset = source.asset
    if source.file then
        if type(getcustomasset) ~= "function" then
            setStatus("Images", slot .. " image: getcustomasset is missing")
            return false
        end
        local ok, result = pcall(getcustomasset, source.file)
        if not ok or type(result) ~= "string" or result == "" then
            setStatus("Images", slot .. " image: getcustomasset failed")
            return false
        end
        asset = result
    end
    Images[slot] = asset
    Settings[slot .. "File"] = source.file or ""
    applyImages()
    applyTheme()
    saveSettings()
    setStatus("Images", slot .. " image applied")
    return true
end

local function setImage(slot, input)
    input = tostring(input or ""):match("^%s*(.-)%s*$")
    Settings[slot .. "Url"] = input
    setStatus("Images", slot .. " image: loading...")
    task.spawn(function()
        local source, why = resolveSource(slot, input)
        if not source then
            setStatus("Images", ("%s image: %s"):format(slot, tostring(why)))
            return
        end
        uiQueue[#uiQueue + 1] = function()
            commitImage(slot, source)
        end
    end)
end

local function clearImage(slot)
    Images[slot] = nil
    Settings[slot .. "Url"], Settings[slot .. "File"] = "", ""
    applyImages()
    applyTheme()
    saveSettings()
    setStatus("Images", slot .. " image cleared")
end

local function restoreImage(slot)
    local file, url = Settings[slot .. "File"], Settings[slot .. "Url"]
    if file ~= "" and type(isfile) == "function" then
        local ok, exists = pcall(isfile, file)
        if ok and exists and commitImage(slot, { file = file }) then
            return
        end
    end
    if url ~= "" then
        setImage(slot, url)
    end
end

-- Widgets -----------------------------------------------------------------
local function create(className, props, parent)
    local instance = Instance.new(className)
    for key, value in pairs(props) do
        instance[key] = value
    end
    instance.Parent = parent
    return instance
end

local function corner(parent, radius)
    local base = radius or 8
    local instance = create("UICorner", { CornerRadius = UDim.new(0, roundedRadius(base)) }, parent)
    Corners[instance] = base
    return instance
end

local function sequence()
    local n = 0
    return function()
        n += 1
        return n
    end
end

local function createLabel(parent, text, position, size, textSize, colorKey, bold)
    local label = create("TextLabel", {
        Text = text,
        Position = position,
        Size = size,
        BackgroundTransparency = 1,
        Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham,
        TextSize = textSize or 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        TextWrapped = true,
    }, parent)
    bind(label, "TextColor3", colorKey or "dim")
    return label
end

local function createButton(parent, text, position, size, onClick, accentStyle)
    local button = create("TextButton", {
        Text = text,
        Position = position,
        Size = size,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        AutoButtonColor = true,
        BorderSizePixel = 0,
    }, parent)
    if accentStyle then
        gradientFill(button, 20)
        bind(button, "TextColor3", "onAccent")
    else
        bind(button, "BackgroundColor3", "button")
        bind(button, "TextColor3", "text")
    end
    corner(button, 8)
    if onClick then
        button.Activated:Connect(onClick)
    end
    return button
end

local function createSwitch(parent, position, onClick)
    local track = create("Frame", {
        Position = position,
        Size = UDim2.fromOffset(38, 20),
        BorderSizePixel = 0,
    }, parent)
    corner(track, 10)
    local knob = create("Frame", {
        Size = UDim2.fromOffset(14, 14),
        Position = UDim2.new(0, 3, 0.5, -7),
        BorderSizePixel = 0,
    }, track)
    bind(knob, "BackgroundColor3", "text")
    corner(knob, 7)
    local hit = create("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "" }, track)
    hit.Activated:Connect(onClick)
    local switch = { on = false }
    function switch.set(on)
        switch.on = on and true or false
        track.BackgroundColor3 = switch.on and Theme.accent or Theme.switchOff
        knob.Position = switch.on and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7)
    end
    Restylers[#Restylers + 1] = function() switch.set(switch.on) end
    switch.set(false)
    return switch
end

local function createRow(parent, order, height)
    local row = create("Frame", {
        Size = UDim2.new(1, -6, 0, height),
        BorderSizePixel = 0,
        LayoutOrder = order,
    }, parent)
    bind(row, "BackgroundColor3", "row")
    card(row, 0.3)
    corner(row, 10)
    return row
end

local function createSection(parent, order, text)
    local label = createLabel(parent, string.upper(text), UDim2.new(), UDim2.new(1, -6, 0, 18), 11, "accent", true)
    label.LayoutOrder = order
    return label
end

local function createHeader(parent, order, title, subtitle)
    local frame = create("Frame", { Size = UDim2.new(1, -6, 0, 50), BackgroundTransparency = 1, LayoutOrder = order }, parent)
    createLabel(frame, title, UDim2.new(0, 2, 0, 0), UDim2.new(1, -4, 0, 28), 20, "text", true)
    createLabel(frame, subtitle, UDim2.new(0, 2, 0, 28), UDim2.new(1, -4, 0, 18), 11, "dim")
    return frame
end

-- Toggle row: title, optional subtitle (up to 3 lines), switch on the right.
local function createToggleRow(parent, order, title, subtitle, getValue, setValue)
    local row = createRow(parent, order, 62)
    createLabel(row, title, UDim2.new(0, 12, 0, 6), UDim2.new(1, -70, 0, 18), 13, "text", true)
    local sub = createLabel(row, subtitle or "", UDim2.new(0, 12, 0, 24), UDim2.new(1, -70, 0, 34), 11, "dim")
    sub.TextYAlignment = Enum.TextYAlignment.Top
    sub.TextTruncate = Enum.TextTruncate.AtEnd
    local switch
    switch = createSwitch(row, UDim2.new(1, -50, 0.5, -10), function()
        setValue(not getValue())
        switch.set(getValue())
        saveSettings()
    end)
    switch.set(getValue())
    Profiles.Refreshers[#Profiles.Refreshers + 1] = function()
        switch.set(getValue())
    end
    return switch
end

-- Slider state shared with the window-level input handlers.
local SliderDrag = { active = nil }

local function createSliderRow(parent, order, title, min, max, step, getValue, setValue, format)
    local row = createRow(parent, order, 54)
    createLabel(row, title, UDim2.new(0, 12, 0, 5), UDim2.new(0.6, 0, 0, 18), 13, "text", true)
    local valueLabel = createLabel(row, "", UDim2.new(0.6, 0, 0, 5), UDim2.new(0.4, -12, 0, 18), 12, "dim")
    valueLabel.TextXAlignment = Enum.TextXAlignment.Right
    local track = create("Frame", {
        Position = UDim2.new(0, 12, 0, 36),
        Size = UDim2.new(1, -24, 0, 6),
        BorderSizePixel = 0,
    }, row)
    bind(track, "BackgroundColor3", "switchOff")
    corner(track, 3)
    local fill = create("Frame", { Size = UDim2.new(0, 0, 1, 0), BorderSizePixel = 0 }, track)
    gradientFill(fill, 0)
    corner(fill, 3)
    local knob = create("Frame", {
        Size = UDim2.fromOffset(14, 14),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        BorderSizePixel = 0,
    }, track)
    bind(knob, "BackgroundColor3", "text")
    corner(knob, 7)

    local function render()
        local value = getValue()
        local alpha = math.clamp((value - min) / (max - min), 0, 1)
        fill.Size = UDim2.new(alpha, 0, 1, 0)
        knob.Position = UDim2.new(alpha, 0, 0.5, 0)
        valueLabel.Text = format(value)
    end

    local function applyX(x)
        local alpha = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
        local raw = min + alpha * (max - min)
        local snapped = math.floor(raw / step + 0.5) * step
        setValue(math.clamp(snapped, min, max))
        Persist.dirty = true -- written once when the mouse button is released
        render()
    end

    local hit = create("TextButton", {
        Position = UDim2.new(0, 0, 0, 26),
        Size = UDim2.new(1, 0, 0, 24),
        BackgroundTransparency = 1,
        Text = "",
    }, row)
    hit.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            SliderDrag.active = applyX
            applyX(input.Position.X)
        end
    end)
    render()
    Profiles.Refreshers[#Profiles.Refreshers + 1] = render
    return { render = render }
end

local function createInput(parent, placeholder, position, size)
    local box = create("TextBox", {
        Position = position,
        Size = size,
        Text = "",
        PlaceholderText = placeholder,
        ClearTextOnFocus = false,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, parent)
    bind(box, "BackgroundColor3", "button")
    bind(box, "TextColor3", "text")
    bind(box, "PlaceholderColor3", "dim")
    corner(box, 8)
    create("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, box)
    return box
end

local AUTO_KEY = "__auto"
local MAX_LIST_ITEMS = 300

local function createList(parent, order, height, onSelect)
    local scroll = create("ScrollingFrame", {
        Size = UDim2.new(1, -6, 0, height),
        BorderSizePixel = 0,
        ScrollBarThickness = 4,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        LayoutOrder = order,
    }, parent)
    bind(scroll, "BackgroundColor3", "panel")
    bind(scroll, "ScrollBarImageColor3", "accent")
    card(scroll, 0.3)
    corner(scroll, 10)
    create("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)
    create("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }, scroll)

    local list = { buttons = {}, selectedKey = AUTO_KEY }

    local function recolor()
        for key, button in pairs(list.buttons) do
            local selected = key == list.selectedKey
            button.BackgroundColor3 = selected and Theme.accent or Theme.button
            button.TextColor3 = selected and Theme.onAccent or Theme.text
        end
    end
    Restylers[#Restylers + 1] = recolor

    function list.select(key)
        list.selectedKey = key
        recolor()
    end

    function list.setItems(items)
        for _, button in pairs(list.buttons) do
            button:Destroy()
        end
        table.clear(list.buttons)
        for index = 1, math.min(#items, MAX_LIST_ITEMS) do
            local item = items[index]
            local button = createButton(scroll, item.text, UDim2.new(), UDim2.new(1, -8, 0, 28), function()
                list.select(item.key)
                onSelect(item.key)
                if not list.noSave then
                    saveSettings()
                end
            end)
            button.LayoutOrder = index
            button.TextXAlignment = Enum.TextXAlignment.Left
            button.TextTruncate = Enum.TextTruncate.AtEnd
            create("UIPadding", { PaddingLeft = UDim.new(0, 10) }, button)
            list.buttons[item.key] = button
        end
        recolor()
    end

    return list
end

local function pickGuiParents()
    local candidates = {}
    if gethui then
        local ok, container = pcall(gethui)
        if ok and container then
            candidates[#candidates + 1] = container
        end
    end
    local okCore, coreGui = pcall(function() return game:GetService("CoreGui") end)
    if okCore and coreGui then
        candidates[#candidates + 1] = coreGui
    end
    candidates[#candidates + 1] = LocalPlayer:WaitForChild("PlayerGui")
    return candidates
end

----------------------------------------------------------------------
-- Panel
----------------------------------------------------------------------
local Panel = { Gui = nil }

local function buildPanel()
    loadSettings()
    local startPreset = presetByName(Settings.theme) or Presets[1]
    Settings.theme = startPreset.name
    loadTheme()

    local gui = create("ScreenGui", {
        Name = "ABSHelperPanel",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 50,
    }, nil)
    local attached = false
    for _, candidate in ipairs(pickGuiParents()) do
        local ok = pcall(function() gui.Parent = candidate end)
        if ok and gui.Parent == candidate then
            attached = true
            break
        end
    end
    if not attached then
        gui:Destroy()
        error("could not parent the panel to any GUI container")
    end
    Panel.Gui = gui

    local WIDTH, HEIGHT, TOP_H, PAD = 780, 556, 40, 8
    local SIDEBAR_W, QUICK_W = 144, 192
    local BODY_TOP, BODY_H = TOP_H + PAD, HEIGHT - TOP_H - PAD * 2
    local CONTENT_X = PAD + SIDEBAR_W + PAD
    local QUICK_X = WIDTH - PAD - QUICK_W
    local CONTENT_W = QUICK_X - PAD - CONTENT_X

    local window = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), -- the window grows and shrinks around its centre
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(WIDTH, HEIGHT),
        BorderSizePixel = 0,
    }, gui)
    bind(window, "BackgroundColor3", "window")
    card(window, 0)
    corner(window, 14)
    local windowStroke = create("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, window)
    local edgeGradient = trackGradient(windowStroke, 45)
    UiRefs.scale = create("UIScale", { Scale = Settings.uiScale }, window)

    -- Background image (first child, so everything else is drawn above it)
    local bgImage = create("ImageLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ScaleType = Enum.ScaleType.Crop,
        Image = "",
        Visible = false,
    }, window)
    corner(bgImage, 14)
    UiRefs.bg = bgImage

    -- Soft light from the top, like the sheen on a glass pane (drawn above the image, below every control).
    local sheen = create("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Active = false,
    }, window)
    corner(sheen, 14)
    create("UIGradient", {
        Rotation = 90,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.84),
            NumberSequenceKeypoint.new(0.35, 0.95),
            NumberSequenceKeypoint.new(1, 1),
        }),
    }, sheen)

    -- Window size, light edge and sheen follow the style settings after every repaint.
    Restylers[#Restylers + 1] = function()
        UiRefs.scale.Scale = Settings.uiScale
        local lightTheme = (0.299 * Theme.window.R + 0.587 * Theme.window.G + 0.114 * Theme.window.B) > 0.6
        sheen.Visible = Settings.glassEdge and not lightTheme
        if Settings.glassEdge then
            local edge = lightTheme and Color3.fromRGB(150, 156, 172) or Color3.new(1, 1, 1)
            windowStroke.Thickness = 1.5
            edgeGradient.Color = ColorSequence.new(edge, edge)
            edgeGradient.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.1),
                NumberSequenceKeypoint.new(0.5, 0.78),
                NumberSequenceKeypoint.new(1, 0.3),
            })
        else
            windowStroke.Thickness = 2
            edgeGradient.Color = ColorSequence.new(Theme.accent, Theme.accent2)
            edgeGradient.Transparency = NumberSequence.new(0)
        end
    end

    -- Title bar (drag handle)
    local titleBar = create("Frame", { Size = UDim2.new(1, 0, 0, TOP_H), BorderSizePixel = 0 }, window)
    bind(titleBar, "BackgroundColor3", "sidebar")
    card(titleBar, 0.35)
    corner(titleBar, 14)
    createLabel(titleBar, "Kawaii Hub", UDim2.new(0, 16, 0, 0), UDim2.new(0, 80, 1, 0), 15, "text", true)
    createLabel(titleBar, "Anime Brawlers Simulator  :3", UDim2.new(0, 98, 0, 0), UDim2.new(0, 280, 1, 0), 11, "dim")
    createButton(titleBar, "-", UDim2.new(1, -74, 0, 8), UDim2.fromOffset(28, 24), function()
        window.Visible = false
    end)
    createButton(titleBar, "X", UDim2.new(1, -40, 0, 8), UDim2.fromOffset(28, 24), function()
        if env.ABS_Instance then
            env.ABS_Instance.Stop()
        end
    end)

    local dragging, dragStart, startPosition = false, nil, nil
    table.insert(Runner.Connections, titleBar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging, dragStart, startPosition = true, input.Position, window.Position
        end
    end))
    table.insert(Runner.Connections, UserInputService.InputChanged:Connect(function(input)
        local moving = input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
        if not moving then
            return
        end
        if SliderDrag.active then
            SliderDrag.active(input.Position.X)
        elseif dragging then
            local delta = input.Position - dragStart
            window.Position = UDim2.new(startPosition.X.Scale, startPosition.X.Offset + delta.X, startPosition.Y.Scale, startPosition.Y.Offset + delta.Y)
        end
    end))
    table.insert(Runner.Connections, UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
            SliderDrag.active = nil
            if Persist.dirty then
                Persist.dirty = false
                saveSettings()
            end
        end
    end))

    -- Sidebar
    local sidebar = create("Frame", {
        Position = UDim2.new(0, PAD, 0, BODY_TOP),
        Size = UDim2.new(0, SIDEBAR_W, 0, BODY_H),
        BorderSizePixel = 0,
    }, window)
    bind(sidebar, "BackgroundColor3", "sidebar")
    card(sidebar, 0.35)
    corner(sidebar, 12)

    local banner = create("Frame", { Position = UDim2.new(0, 8, 0, 8), Size = UDim2.new(1, -16, 0, 64), BorderSizePixel = 0 }, sidebar)
    gradientFill(banner, 35)
    corner(banner, 10)
    local bannerImage = create("ImageLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ScaleType = Enum.ScaleType.Crop,
        Image = "",
        Visible = false,
    }, banner)
    corner(bannerImage, 10)
    UiRefs.banner = bannerImage
    local bannerTitle = createLabel(banner, "Kawaii Hub", UDim2.new(0, 0, 0, 10), UDim2.new(1, 0, 0, 26), 18, "onAccent", true)
    bannerTitle.TextXAlignment = Enum.TextXAlignment.Center
    local bannerSub = createLabel(banner, "~ kawaii mode ~", UDim2.new(0, 0, 0, 36), UDim2.new(1, 0, 0, 18), 10, "onAccent")
    bannerSub.TextXAlignment = Enum.TextXAlignment.Center
    UiRefs.bannerTexts = { bannerTitle, bannerSub }

    -- Tabs sit under small group headings. The list scrolls on its own if the window is scaled down.
    local tabGroups = {
        { "Automation", { "Farm", "Star", "Click", "Trial" } },
        { "Fighters", { "Equip", "Fuse" } },
        { "Game", { "Tweaks", "Webhook" } },
        { "Hub", { "Appearance", "Profiles" } },
    }
    local tabNames = {}
    for _, group in ipairs(tabGroups) do
        for _, tabName in ipairs(group[2]) do
            tabNames[#tabNames + 1] = tabName
        end
    end
    local tabButtons, tabFrames, onTabShown = {}, {}, {}
    local currentTab = "Farm"
    local function paintTabs()
        for _, tabName in ipairs(tabNames) do
            local active = tabName == currentTab
            local button = tabButtons[tabName]
            button.BackgroundColor3 = Theme.accent
            button.BackgroundTransparency = active and 0 or 1
            button.TextColor3 = active and Theme.onAccent or Theme.text
        end
    end
    Restylers[#Restylers + 1] = paintTabs
    local function showTab(name)
        currentTab = name
        for _, tabName in ipairs(tabNames) do
            tabFrames[tabName].Visible = (tabName == name)
        end
        paintTabs()
        if onTabShown[name] then
            onTabShown[name]()
        end
    end

    local tabList = create("ScrollingFrame", {
        Position = UDim2.new(0, 0, 0, 78),
        Size = UDim2.new(1, 0, 1, -78 - 96),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, sidebar)
    bind(tabList, "ScrollBarImageColor3", "accent")
    create("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, tabList)
    create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, tabList)

    local listOrder = sequence()
    for _, group in ipairs(tabGroups) do
        local heading = createLabel(tabList, string.upper(group[1]), UDim2.new(), UDim2.new(1, 0, 0, 16), 10, "dim", true)
        heading.LayoutOrder = listOrder()
        create("UIPadding", { PaddingLeft = UDim.new(0, 4) }, heading)
        for _, name in ipairs(group[2]) do
            local button = create("TextButton", {
                Text = name,
                Size = UDim2.new(1, 0, 0, 26),
                LayoutOrder = listOrder(),
                Font = Enum.Font.GothamMedium,
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left,
                AutoButtonColor = false,
                BorderSizePixel = 0,
            }, tabList)
            corner(button, 8)
            create("UIPadding", { PaddingLeft = UDim.new(0, 12) }, button)
            button.Activated:Connect(function()
                showTab(name)
            end)
            tabButtons[name] = button

            local frame = create("ScrollingFrame", {
                Position = UDim2.new(0, CONTENT_X, 0, BODY_TOP),
                Size = UDim2.new(0, CONTENT_W, 0, BODY_H),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ScrollBarThickness = 4,
                CanvasSize = UDim2.new(),
                AutomaticCanvasSize = Enum.AutomaticSize.Y,
                Visible = false,
            }, window)
            bind(frame, "ScrollBarImageColor3", "accent")
            create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, frame)
            tabFrames[name] = frame
        end
    end

    local hotkeyHint = createLabel(sidebar, "RightShift shows / hides the hub", UDim2.new(0, 10, 1, -96), UDim2.new(1, -20, 0, 30), 10, "dim")
    hotkeyHint.TextYAlignment = Enum.TextYAlignment.Bottom

    -- User badge (bottom of the sidebar)
    local badge = create("Frame", {
        Position = UDim2.new(0, 6, 1, -54),
        Size = UDim2.new(1, -12, 0, 48),
        BorderSizePixel = 0,
    }, sidebar)
    bind(badge, "BackgroundColor3", "row")
    corner(badge, 10)
    local avatar = create("ImageLabel", {
        Position = UDim2.new(0, 6, 0.5, -17),
        Size = UDim2.fromOffset(34, 34),
        BorderSizePixel = 0,
        Image = "",
    }, badge)
    bind(avatar, "BackgroundColor3", "button")
    corner(avatar, 17)
    task.spawn(function()
        local ok, thumbnail = pcall(Players.GetUserThumbnailAsync, Players, LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size60x60)
        if ok and thumbnail then
            -- the GUI write goes through the main-thread queue, like every other worker-to-GUI update
            uiQueue[#uiQueue + 1] = function()
                if avatar.Parent then
                    avatar.Image = thumbnail
                end
            end
        end
    end)
    createLabel(badge, LocalPlayer.DisplayName, UDim2.new(0, 46, 0, 7), UDim2.new(1, -50, 0, 16), 12, "text", true)
    createLabel(badge, "@" .. LocalPlayer.Name, UDim2.new(0, 46, 0, 24), UDim2.new(1, -50, 0, 14), 10, "dim")

    -- Quick panel (master switches + live status)
    local quick = create("Frame", {
        Position = UDim2.new(0, QUICK_X, 0, BODY_TOP),
        Size = UDim2.new(0, QUICK_W, 0, BODY_H),
        BorderSizePixel = 0,
    }, window)
    bind(quick, "BackgroundColor3", "sidebar")
    card(quick, 0.35)
    corner(quick, 12)
    createLabel(quick, "QUICK SWITCHES", UDim2.new(0, 12, 0, 8), UDim2.new(1, -24, 0, 18), 11, "accent", true)

    local quickSwitches = {}
    local quickNames = { "Farm", "Hatch", "Click", "Trial", "Equip", "Fuse" }
    local quickTitles = { Farm = "Auto Farm", Click = "Auto Click", Trial = "Auto Trial", Equip = "Auto Equip Best", Fuse = "Auto Fuse", Hatch = "Auto Star" }
    for index, name in ipairs(quickNames) do
        local item = create("Frame", {
            Position = UDim2.new(0, 8, 0, 30 + (index - 1) * 52),
            Size = UDim2.new(1, -16, 0, 48),
            BorderSizePixel = 0,
        }, quick)
        bind(item, "BackgroundColor3", "row")
        corner(item, 10)
        createLabel(item, quickTitles[name], UDim2.new(0, 10, 0, 4), UDim2.new(1, -62, 0, 20), 12, "text", true)
        quickSwitches[name] = createSwitch(item, UDim2.new(1, -46, 0, 6), function()
            toggleFeature(name)
        end)
        local statusLabel = createLabel(item, Status[name], UDim2.new(0, 10, 0, 24), UDim2.new(1, -20, 0, 22), 10, "dim")
        statusLabel.TextYAlignment = Enum.TextYAlignment.Top
        statusLabels[name] = statusLabel
    end
    createLabel(quick, "Game says:", UDim2.new(0, 12, 1, -78), UDim2.new(1, -24, 0, 14), 10, "accent", true)
    local gameLabel = createLabel(quick, Status.Game, UDim2.new(0, 12, 1, -62), UDim2.new(1, -24, 0, 56), 10, "dim")
    gameLabel.TextYAlignment = Enum.TextYAlignment.Top
    statusLabels.Game = gameLabel

    applyToggles = function()
        for _, name in ipairs(quickNames) do
            quickSwitches[name].set(Runner.Running[name] == true)
        end
    end
    syncToggles()
    statusDirty = true
    -- created here, on the main script thread, so it keeps the identity that may touch the GUI
    table.insert(Runner.Connections, game:GetService("RunService").Heartbeat:Connect(flushUi))

    ------------------------------------------------------------------
    -- Farm tab
    ------------------------------------------------------------------
    local farmTab = tabFrames.Farm
    local farmOrder = sequence()
    createHeader(farmTab, farmOrder(), "Auto Farm", "Attacks the nearest mob with all your fighters")
    createSection(farmTab, farmOrder(), "Attack loop")
    createToggleRow(farmTab, farmOrder(), "Cycle off/on + spam", "Wipes the farm state on a timer and resends the attack every click delay",
        function() return Config.Farm.CycleMode end,
        function(value) Config.Farm.CycleMode = value end)
    createSliderRow(farmTab, farmOrder(), "Cycle every", 0.5, 5, 0.1,
        function() return Config.Farm.CycleSeconds end,
        function(value) Config.Farm.CycleSeconds = value end,
        function(value) return ("%.1fs (uncalibrated)"):format(value) end)
    createSliderRow(farmTab, farmOrder(), "Click delay", 0.1, 1.0, 0.05,
        function() return Config.Farm.FireGap end,
        function(value) Config.Farm.FireGap = value end,
        function(value) return ("%.2fs"):format(value) end)
    createSection(farmTab, farmOrder(), "Movement and checks")
    createToggleRow(farmTab, farmOrder(), "Teleport to mob", "Move next to the nearest matching mob when none is in range",
        function() return Config.Farm.Teleport end,
        function(value) Config.Farm.Teleport = value end)
    createToggleRow(farmTab, farmOrder(), "Verify hits", "Watch the mob's Health; re-send the attack, then skip the mob if it takes no damage",
        function() return Config.Farm.HitCheck end,
        function(value) Config.Farm.HitCheck = value end)
    createSliderRow(farmTab, farmOrder(), "No-damage timeout", 2, 15, 1,
        function() return Config.Farm.HitTimeout end,
        function(value) Config.Farm.HitTimeout = value end,
        function(value) return ("%ds (uncalibrated)"):format(value) end)
    createSection(farmTab, farmOrder(), "Target mob")

    local mobHeaderRow = createRow(farmTab, farmOrder(), 36)
    createLabel(mobHeaderRow, "Pick what to farm", UDim2.new(0, 12, 0, 0), UDim2.new(0.6, 0, 1, 0), 13, "text", true)
    local mobList
    local function refreshMobs()
        local counts, names = {}, {}
        local world = currentWorld()
        local worldEntry = GameConfig and GameConfig.Worlds and GameConfig.Worlds[world]
        if worldEntry and type(worldEntry.NPCs) == "table" then
            for _, npcEntry in ipairs(worldEntry.NPCs) do
                local name = npcEntry.ModelName or npcEntry.Name
                if type(name) == "string" and counts[name] == nil then
                    counts[name] = 0
                    names[#names + 1] = name
                end
            end
        end
        local container = Workspace:FindFirstChild(Config.Farm.NpcFolderName)
        if container then
            local children = container:GetChildren()
            for index = 1, math.min(#children, 2000) do
                local npc = children[index]
                if validNpc(npc) then
                    if counts[npc.Name] == nil then
                        counts[npc.Name] = 0
                        names[#names + 1] = npc.Name
                    end
                    counts[npc.Name] += 1
                end
            end
        end
        local items = { { key = AUTO_KEY, text = "Any mob (nearest)" } }
        for _, name in ipairs(names) do
            items[#items + 1] = { key = name, text = ("%s   (alive: %d)"):format(name, counts[name]) }
        end
        mobList.setItems(items)
        mobList.select(Config.Farm.MobName or AUTO_KEY)
    end
    createButton(mobHeaderRow, "Refresh", UDim2.new(1, -80, 0.5, -12), UDim2.fromOffset(70, 24), function()
        refreshMobs()
    end, true)
    mobList = createList(farmTab, farmOrder(), 190, function(key)
        Config.Farm.MobName = (key ~= AUTO_KEY) and key or nil
        resetFarm()
    end)
    onTabShown.Farm = refreshMobs

    ------------------------------------------------------------------
    -- Click tab
    ------------------------------------------------------------------
    local clickTab = tabFrames.Click
    local clickOrder = sequence()
    createHeader(clickTab, clickOrder(), "Auto Click", "Sends the damage-per-click button as a request, with the delay you choose")
    createSection(clickTab, clickOrder(), "Speed")
    createSliderRow(clickTab, clickOrder(), "Click delay", 1, 50, 1,
        function() return Config.Click.DelayMs end,
        function(value) Config.Click.DelayMs = value end,
        function(value) return ("%.0f ms = %.0f/s"):format(value, 1000 / math.max(value, 1)) end)
    createToggleRow(clickTab, clickOrder(), "Stay at the game's limit", "Never above DPCMaxClicksPerSecond from GameConfig (6 in this dump)",
        function() return Config.Click.CapAtGameLimit end,
        function(value) Config.Click.CapAtGameLimit = value end)
    createSection(clickTab, clickOrder(), "Feedback")
    createToggleRow(clickTab, clickOrder(), "Show the button press", "Pulses the round DPC button on screen like a real click",
        function() return Config.Click.ShowPress end,
        function(value) Config.Click.ShowPress = value end)

    ------------------------------------------------------------------
    -- Trial tab
    ------------------------------------------------------------------
    local trialTab = tabFrames.Trial
    local trialOrder = sequence()
    createHeader(trialTab, trialOrder(), "Auto Trial", "Joins when it opens, clears the rooms, leaves at your limit, puts you back")
    createSection(trialTab, trialOrder(), "Actions")
    createToggleRow(trialTab, trialOrder(), "Kill room mobs", "Attacks every live mob of this run, nearest first (AttackTarget, like Auto Farm)",
        function() return Config.Trial.KillMobs end,
        function(value) Config.Trial.KillMobs = value end)
    createToggleRow(trialTab, trialOrder(), "Press the room button", "When no mob is left: stands on TrialButton and fires its prompt, click detector or touch",
        function() return Config.Trial.PressButton end,
        function(value) Config.Trial.PressButton = value end)
    createToggleRow(trialTab, trialOrder(), "Walk into the exit portal", "Moves next to the portal once the game enables it, so the next room loads",
        function() return Config.Trial.UsePortal end,
        function(value) Config.Trial.UsePortal = value end)
    createSection(trialTab, trialOrder(), "Join and leave")
    createToggleRow(trialTab, trialOrder(), "Join when it opens", "Saves your world and spot, enters the Trial Chamber when the game opens it; Farm and Star wait meanwhile",
        function() return Config.Trial.AutoJoin end,
        function(value) Config.Trial.AutoJoin = value end)
    createSliderRow(trialTab, trialOrder(), "Room limit", 0, 100, 1,
        function() return Config.Trial.RoomLimit end,
        function(value) Config.Trial.RoomLimit = math.floor(value) end,
        function(value)
            value = math.floor(value)
            return value == 0 and "no limit" or ("leave after room %d is clear"):format(value)
        end)
    createToggleRow(trialTab, trialOrder(), "Press RETURN on the result", "Sends the game's own Return once the result screen is up",
        function() return Config.Trial.AutoReturn end,
        function(value) Config.Trial.AutoReturn = value end)
    createToggleRow(trialTab, trialOrder(), "Go back to my spot afterwards", "Travels back to the world you were in and stands where you were, then Farm and Star carry on",
        function() return Config.Trial.ReturnHome end,
        function(value) Config.Trial.ReturnHome = value end)
    createSliderRow(trialTab, trialOrder(), "Join lead time", 5, 55, 1,
        function() return Config.Trial.JoinLeadSeconds end,
        function(value) Config.Trial.JoinLeadSeconds = math.floor(value) end,
        function(value) return ("%ds before it opens (uncalibrated)"):format(math.floor(value)) end)
    createSection(trialTab, trialOrder(), "Timing")
    createSliderRow(trialTab, trialOrder(), "Button retry", 0.5, 5, 0.1,
        function() return Config.Trial.ButtonGap end,
        function(value) Config.Trial.ButtonGap = value end,
        function(value) return ("%.1fs (uncalibrated)"):format(value) end)

    ------------------------------------------------------------------
    -- Equip tab
    ------------------------------------------------------------------
    local equipTab = tabFrames.Equip
    local equipOrder = sequence()
    createHeader(equipTab, equipOrder(), "Auto Equip Best", "Keeps your strongest fighters equipped")
    createSection(equipTab, equipOrder(), "Rules")
    createToggleRow(equipTab, equipOrder(), "Prefer higher level", "Same rarity: the fighter with the higher Level is equipped first",
        function() return Config.Equip.TieByLevel end,
        function(value) Config.Equip.TieByLevel = value end)
    createSliderRow(equipTab, equipOrder(), "Check every", 1, 10, 1,
        function() return Config.Equip.Interval end,
        function(value) Config.Equip.Interval = value end,
        function(value) return ("%ds (uncalibrated)"):format(value) end)

    ------------------------------------------------------------------
    -- Star tab
    ------------------------------------------------------------------
    local starTab = tabFrames.Star
    local starOrder = sequence()
    createHeader(starTab, starOrder(), "Auto Star", "Opens a star again and again")
    createSection(starTab, starOrder(), "Opening")
    createSliderRow(starTab, starOrder(), "Open delay", 0.2, 2.0, 0.1,
        function() return Config.Hatch.Interval end,
        function(value) Config.Hatch.Interval = value end,
        function(value) return ("%.1fs"):format(value) end)
    createToggleRow(starTab, starOrder(), "Stand at the star", "Move next to the star first; it only opens within " .. tostring(gameSetting("StarOpenDistance", 18)) .. " studs",
        function() return Config.Hatch.MoveToStar end,
        function(value) Config.Hatch.MoveToStar = value end)
    createSection(starTab, starOrder(), "Star to open")
    local starList
    local starSelections = {}
    local function starKey(world, id)
        return tostring(world) .. "|" .. tostring(id)
    end
    local function refreshStars()
        table.clear(starSelections)
        local items = { { key = AUTO_KEY, text = "Auto: first star of the current world" } }
        local worlds = GameConfig and GameConfig.Worlds
        local here = currentWorld()
        if type(worlds) == "table" then
            for world = 1, math.min(#worlds, 50) do
                local worldEntry = worlds[world]
                local gachas = worldEntry and worldEntry.Gachas
                if type(gachas) == "table" then
                    for _, gacha in ipairs(gachas) do
                        local key = starKey(world, gacha.Id)
                        starSelections[key] = { world = world, id = gacha.Id }
                        items[#items + 1] = {
                            key = key,
                            text = ("%s[%s] %s  (base %s)"):format(world == here and "* " or "", tostring(worldEntry.Name or world), tostring(gacha.Name or gacha.Id), tostring(gacha.Cost or "?")),
                        }
                    end
                end
            end
        end
        starList.setItems(items)
        if Config.Hatch.GachaId ~= nil then
            starList.select(starKey(Config.Hatch.World, Config.Hatch.GachaId))
        else
            starList.select(AUTO_KEY)
        end
    end
    starList = createList(starTab, starOrder(), 210, function(key)
        if key == AUTO_KEY then
            Config.Hatch.World, Config.Hatch.GachaId = nil, nil
            return
        end
        local selection = starSelections[key]
        if selection then
            Config.Hatch.World, Config.Hatch.GachaId = selection.world, selection.id
        end
    end)
    createLabel(starTab, "* = your current world. Cost is the base cost from GameConfig; the real price can differ.", UDim2.new(), UDim2.new(1, -6, 0, 28), 10, "dim").LayoutOrder = starOrder()
    onTabShown.Star = refreshStars

    ------------------------------------------------------------------
    -- Fuse tab
    ------------------------------------------------------------------
    local fuseTab = tabFrames.Fuse
    local fuseOrder = sequence()
    createHeader(fuseTab, fuseOrder(), "Auto Fuse", "Feeds spare fighters into one fighter for EXP")
    createSection(fuseTab, fuseOrder(), "Materials")
    createToggleRow(fuseTab, fuseOrder(), "Skip Shiny", "Never use Shiny fighters as material",
        function() return Config.Fuse.SkipShiny end,
        function(value) Config.Fuse.SkipShiny = value end)
    local rarityRow = createRow(fuseTab, fuseOrder(), 42)
    createLabel(rarityRow, "Material rarity up to", UDim2.new(0, 12, 0, 0), UDim2.new(0.55, 0, 1, 0), 13, "text", true)
    local rarityButton
    rarityButton = createButton(rarityRow, Config.Fuse.MaterialMaxRarity, UDim2.new(1, -112, 0.5, -12), UDim2.fromOffset(100, 24), function()
        local nextRank = (rarityRankOf(Config.Fuse.MaterialMaxRarity) % #RarityOrder) + 1
        Config.Fuse.MaterialMaxRarity = RarityOrder[nextRank]
        rarityButton.Text = Config.Fuse.MaterialMaxRarity
        saveSettings()
    end, true)
    createSliderRow(fuseTab, fuseOrder(), "Materials per fuse", 1, 1000, 1,
        function() return Config.Fuse.MaxMaterialsPerCall end,
        function(value) Config.Fuse.MaxMaterialsPerCall = value end,
        function(value) return ("%d (uncalibrated)"):format(value) end)
    createSection(fuseTab, fuseOrder(), "Receiver")

    local fuseHeaderRow = createRow(fuseTab, fuseOrder(), 36)
    createLabel(fuseHeaderRow, "Fighter that receives EXP", UDim2.new(0, 12, 0, 0), UDim2.new(0.65, 0, 1, 0), 13, "text", true)
    local fuseList
    local function refreshFighters()
        local inventory = fetchInventory()
        if not inventory then
            setStatus("Game", "could not read inventory (GetSnapshot failed)")
            return
        end
        local fighters = {}
        for index = 1, math.min(#inventory, 5000) do
            fighters[#fighters + 1] = inventory[index]
        end
        table.sort(fighters, function(a, b)
            local rankA, rankB = rarityRankOf(a.Rarity), rarityRankOf(b.Rarity)
            if rankA ~= rankB then
                return rankA > rankB
            end
            return (tonumber(a.Level) or 1) > (tonumber(b.Level) or 1)
        end)
        local items = { { key = AUTO_KEY, text = "Auto: best equipped fighter below max level" } }
        for _, item in ipairs(fighters) do
            if item.UID ~= nil then
                items[#items + 1] = {
                    key = item.UID,
                    text = ("%s%s  [%s]  Lv %s"):format(item.Equipped and "[E] " or "", fighterName(item), tostring(item.Rarity), tostring(item.Level or 1)),
                }
            end
        end
        fuseList.setItems(items)
        fuseList.select(Config.Fuse.TargetUid or AUTO_KEY)
    end
    createButton(fuseHeaderRow, "Refresh", UDim2.new(1, -80, 0.5, -12), UDim2.fromOffset(70, 24), function()
        refreshFighters()
    end, true)
    fuseList = createList(fuseTab, fuseOrder(), 190, function(key)
        Config.Fuse.TargetUid = (key ~= AUTO_KEY) and key or nil
    end)
    onTabShown.Fuse = refreshFighters

    ------------------------------------------------------------------
    -- Webhook tab: Secret and Secret Shiny alerts to Discord
    ------------------------------------------------------------------
    do
        local web = Runner.Webhook
        local tab = tabFrames.Webhook
        local order = sequence()
        createHeader(tab, order(), "Discord Webhook", "Posts to a Discord channel when you hatch a Secret or a Secret Shiny, with your name and avatar")
        createToggleRow(tab, order(), "Send alerts", "Master switch for the webhook",
            function() return Config.Webhook.Enabled end,
            function(value) Config.Webhook.Enabled = value end)
        createToggleRow(tab, order(), "Alert on Secret", "A Secret fighter that is not Shiny",
            function() return Config.Webhook.NotifySecret end,
            function(value) Config.Webhook.NotifySecret = value end)
        createToggleRow(tab, order(), "Alert on Secret Shiny", "A Shiny Secret fighter",
            function() return Config.Webhook.NotifyShiny end,
            function(value) Config.Webhook.NotifyShiny = value end)

        createSection(tab, order(), "Webhook URL")
        local urlRow = createRow(tab, order(), 92)
        createLabel(urlRow, "Discord webhook URL (the token stays hidden while you are not typing)", UDim2.new(0, 12, 0, 5), UDim2.new(1, -24, 0, 18), 12, "text", true)
        local urlBox = createInput(urlRow, "https://discord.com/api/webhooks/<id>/<token>", UDim2.new(0, 12, 0, 28), UDim2.new(1, -24, 0, 26))
        local function paintUrl(editing)
            local url = Config.Webhook.Url
            urlBox.Text = (editing or url == "") and url or web.Mask(url)
        end
        paintUrl(false)
        urlBox.Focused:Connect(function()
            paintUrl(true)
        end)
        urlBox.FocusLost:Connect(function()
            local typed = urlBox.Text
            if typed:match("^%s*$") then
                Config.Webhook.Url = ""
                setStatus("Webhook", "webhook URL cleared")
            else
                local clean = web.CleanUrl(typed)
                if clean then
                    Config.Webhook.Url = clean
                    setStatus("Webhook", "URL saved")
                else
                    setStatus("Webhook", "that is not a Discord webhook URL (https://discord.com/api/webhooks/<id>/<token>), the old one was kept")
                end
            end
            saveSettings()
            paintUrl(false)
        end)
        createButton(urlRow, "Test Secret", UDim2.new(0, 12, 0, 60), UDim2.fromOffset(120, 24), function()
            web.Test(false)
        end, true)
        createButton(urlRow, "Test Secret Shiny", UDim2.new(0, 140, 0, 60), UDim2.fromOffset(150, 24), function()
            web.Test(true)
        end)

        createSection(tab, order(), "Messages")
        local function messageRow(title, key)
            local row = createRow(tab, order(), 96)
            createLabel(row, title, UDim2.new(0, 12, 0, 5), UDim2.new(1, -24, 0, 18), 13, "text", true)
            local box = createInput(row, "message", UDim2.new(0, 12, 0, 28), UDim2.new(1, -24, 0, 26))
            box.Text = Config.Webhook[key]
            createLabel(row, "Placeholders: {display} {user} {userid} {fighter} {type} {rarity} {shiny} {world}", UDim2.new(0, 12, 0, 58), UDim2.new(1, -24, 0, 32), 10, "dim")
            box.FocusLost:Connect(function()
                local text = box.Text:sub(1, web.MaxMessage)
                Config.Webhook[key] = text
                box.Text = text
                saveSettings()
            end)
        end
        messageRow("Message for a Secret", "SecretMessage")
        messageRow("Message for a Secret Shiny", "ShinyMessage")

        createSection(tab, order(), "Status")
        local webStatus = createLabel(tab, Status.Webhook, UDim2.new(), UDim2.new(1, -6, 0, 44), 11, "accent")
        webStatus.TextYAlignment = Enum.TextYAlignment.Top
        webStatus.LayoutOrder = order()
        statusLabels.Webhook = webStatus
    end

    ------------------------------------------------------------------
    -- Settings tab: themes, images from links, window
    ------------------------------------------------------------------
    local orders = { Appearance = sequence(), Tweaks = sequence(), Profiles = sequence() }

    ------------------------------------------------------------------
    -- Appearance: colours, glass and images
    ------------------------------------------------------------------
    createHeader(tabFrames.Appearance, orders.Appearance(), "Appearance", "Colours, glass look and background images")
    createSection(tabFrames.Appearance, orders.Appearance(), "Theme")
    local chipRows = math.ceil(#Presets / 3)
    local chipFrame = create("Frame", { Size = UDim2.new(1, -6, 0, chipRows * 36 + (chipRows - 1) * 8), BackgroundTransparency = 1, LayoutOrder = orders.Appearance() }, tabFrames.Appearance)
    create("UIGridLayout", {
        CellSize = UDim2.new(0, 130, 0, 36),
        CellPadding = UDim2.new(0, 6, 0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
        FillDirectionMaxCells = 3,
    }, chipFrame)
    local CHIP_LABELS = { Snow = "Snow (white)", Onyx = "Onyx (black)", Crimson = "Crimson (red)" }
    local chipStrokes = {}
    -- Chips are lifted towards the accent so they read as colours instead of near-black squares. Light themes keep their own base,
    -- Onyx stays a lifted black (it is the black theme).
    local function luminance(color)
        return 0.299 * color.R + 0.587 * color.G + 0.114 * color.B
    end
    local function chipColor(preset)
        if luminance(preset.window) > 0.5 then
            return preset.window
        end
        if preset.name == "Onyx" then
            return preset.button
        end
        return preset.button:Lerp(preset.accent, 0.3)
    end
    for index, preset in ipairs(Presets) do
        local chip = create("TextButton", {
            Text = CHIP_LABELS[preset.name] or preset.name,
            BackgroundColor3 = chipColor(preset),
            TextColor3 = luminance(chipColor(preset)) > 0.55 and Color3.fromRGB(20, 20, 26) or preset.text,
            Font = Enum.Font.GothamBold,
            TextSize = 12,
            AutoButtonColor = true,
            BorderSizePixel = 0,
            LayoutOrder = index,
        }, chipFrame)
        corner(chip, 10)
        -- the accent shows as a thin bar, so Onyx reads as black and Snow as white
        local accentBar = create("Frame", {
            Position = UDim2.new(0, 10, 1, -8), Size = UDim2.new(1, -20, 0, 3),
            BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
        }, chip)
        create("UICorner", { CornerRadius = UDim.new(0, 2) }, accentBar)
        create("UIGradient", { Color = ColorSequence.new(preset.accent, preset.accent2) }, accentBar)
        local chipStroke = create("UIStroke", { Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Transparency = 0.8 }, chip)
        bind(chipStroke, "Color", "text")
        chipStrokes[preset.name] = chipStroke
        chip.Activated:Connect(function()
            setPreset(preset.name)
        end)
    end
    local function paintChips()
        for name, stroke in pairs(chipStrokes) do
            stroke.Transparency = (name == Settings.theme) and 0 or 0.8
        end
    end
    Restylers[#Restylers + 1] = paintChips
    paintChips()

    createSection(tabFrames.Appearance, orders.Appearance(), "Glass and style")
    local function styleSlider(title, min, max, step, key, scale, format)
        createSliderRow(tabFrames.Appearance, orders.Appearance(), title, min, max, step,
            function() return math.floor(Settings[key] * scale + 0.5) end,
            function(value)
                Settings[key] = value / scale
                Persist.dirty = true
                loadTheme()
                applyTheme()
            end,
            format)
    end
    local function percent(value) return ("%d%%"):format(value) end
    styleSlider("Glass (see-through panels)", 0, 70, 5, "glass", 100, percent)
    createToggleRow(tabFrames.Appearance, orders.Appearance(), "Glass edge and sheen", "A thin light edge and a soft shine from the top, like a glass pane. Off: plain accent border",
        function() return Settings.glassEdge end,
        function(value)
            Settings.glassEdge = value
            applyTheme()
        end)
    styleSlider("Roundness", 50, 160, 10, "rounding", 100, percent)
    styleSlider("Window size", 80, 125, 5, "uiScale", 100, percent)
    createToggleRow(tabFrames.Appearance, orders.Appearance(), "Custom accent colour", "Replaces the theme's accent with the colour picked below",
        function() return Settings.accentOn end,
        function(value)
            Settings.accentOn = value
            loadTheme()
            applyTheme()
        end)
    do
        local swatchRow = createRow(tabFrames.Appearance, orders.Appearance(), 68)
        createLabel(swatchRow, "Accent colours", UDim2.new(0, 12, 0, 5), UDim2.new(1, -24, 0, 18), 13, "text", true)
        -- name, hue, saturation, brightness. Black first, then white, then the rest of the rainbow.
        local swatches = {
            { "Black", 0, 0, 0 }, { "White", 0, 0, 1 }, { "Red", 0, 0.85, 1 }, { "Orange", 0.07, 0.8, 1 },
            { "Yellow", 0.15, 0.75, 1 }, { "Green", 0.38, 0.7, 0.9 }, { "Cyan", 0.5, 0.7, 1 },
            { "Blue", 0.6, 0.75, 1 }, { "Purple", 0.75, 0.6, 1 }, { "Pink", 0.93, 0.55, 1 },
        }
        for index, swatch in ipairs(swatches) do
            local dot = create("TextButton", {
                Text = "",
                Position = UDim2.new(0, 12 + (index - 1) * 37, 0, 32),
                Size = UDim2.fromOffset(28, 28),
                BackgroundColor3 = Color3.fromHSV(swatch[2], swatch[3], swatch[4]),
                BorderSizePixel = 0,
                AutoButtonColor = true,
            }, swatchRow)
            create("UICorner", { CornerRadius = UDim.new(0, 14) }, dot)
            create("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.55, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, dot)
            dot.Activated:Connect(function()
                Settings.accentOn = true
                Settings.accentHue, Settings.accentSat, Settings.accentVal = swatch[2], swatch[3], swatch[4]
                loadTheme()
                applyTheme()
                for _, refresh in ipairs(Profiles.Refreshers) do
                    pcall(refresh)
                end
                saveSettings()
            end)
        end
    end
    styleSlider("Accent hue", 0, 360, 5, "accentHue", 360, function(value) return ("%d deg"):format(value) end)
    styleSlider("Accent saturation", 0, 100, 5, "accentSat", 100, percent)
    styleSlider("Accent brightness", 0, 100, 5, "accentVal", 100, percent)

    createSection(tabFrames.Appearance, orders.Appearance(), "Images from a link")
    local function createImageCard(order, title, slot)
        local imageCard = createRow(tabFrames.Appearance, order, 98)
        createLabel(imageCard, title, UDim2.new(0, 12, 0, 5), UDim2.new(1, -24, 0, 18), 13, "text", true)
        local input = createInput(imageCard, "https://... .png / .jpg   or   rbxassetid://123", UDim2.new(0, 12, 0, 28), UDim2.new(1, -24, 0, 28))
        input.Text = Settings[slot .. "Url"]
        Profiles.Refreshers[#Profiles.Refreshers + 1] = function()
            input.Text = Settings[slot .. "Url"]
        end
        createButton(imageCard, "Apply", UDim2.new(0, 12, 0, 64), UDim2.fromOffset(90, 26), function()
            setImage(slot, input.Text)
        end, true)
        createButton(imageCard, "Clear", UDim2.new(0, 110, 0, 64), UDim2.fromOffset(90, 26), function()
            input.Text = ""
            clearImage(slot)
        end)
    end
    createImageCard(orders.Appearance(), "Background image", "bg")
    createImageCard(orders.Appearance(), "Banner image (top of the sidebar)", "banner")
    createSliderRow(tabFrames.Appearance, orders.Appearance(), "Background visibility", 10, 90, 5,
        function() return math.floor(Settings.visibility * 100 + 0.5) end,
        function(value)
            Settings.visibility = value / 100
            Persist.dirty = true
            applyImages()
        end,
        function(value) return ("%d%%"):format(value) end)
    local imageHint = createLabel(tabFrames.Appearance, "Direct link to a png or jpg (not a web page), or an asset id. Links are downloaded once and cached in the ABSHub folder of the executor.", UDim2.new(), UDim2.new(1, -6, 0, 40), 10, "dim")
    imageHint.LayoutOrder = orders.Appearance()
    imageHint.TextYAlignment = Enum.TextYAlignment.Top
    local imageStatus = createLabel(tabFrames.Appearance, Status.Images, UDim2.new(), UDim2.new(1, -6, 0, 28), 11, "accent")
    imageStatus.LayoutOrder = orders.Appearance()
    statusLabels.Images = imageStatus


    ------------------------------------------------------------------
    -- Tweaks: safety, movement and graphics
    ------------------------------------------------------------------
    createHeader(tabFrames.Tweaks, orders.Tweaks(), "Game tweaks", "Safety, graphics and movement")
    createSection(tabFrames.Tweaks, orders.Tweaks(), "Safety")
    createToggleRow(tabFrames.Tweaks, orders.Tweaks(), "Anti AFK", "Stops the idle kick: a VirtualUser pulse when Roblox reports you idle, plus one every 4 minutes",
        function() return Settings.antiAfk end,
        function(value) Settings.antiAfk = value end)

    createSection(tabFrames.Tweaks, orders.Tweaks(), "Performance mode")
    do
        local perfRow = createRow(tabFrames.Tweaks, orders.Tweaks(), 104)
        createLabel(perfRow, "Graphics preset", UDim2.new(0, 12, 0, 5), UDim2.new(1, -24, 0, 18), 13, "text", true)
        local perfButtons = {}
        local function paintPerf()
            for name, button in pairs(perfButtons) do
                local active = name == Config.Performance.Mode
                button.BackgroundColor3 = active and Theme.accent or Theme.button
                button.TextColor3 = active and Theme.onAccent or Theme.text
            end
        end
        for index, name in ipairs(Perf.Order) do
            perfButtons[name] = createButton(perfRow, name, UDim2.new(0, 12 + (index - 1) * 97, 0, 28), UDim2.fromOffset(91, 28), function()
                Perf.setMode(name)
                paintPerf()
                saveSettings()
            end)
        end
        Restylers[#Restylers + 1] = paintPerf
        paintPerf()
        local perfStatus = createLabel(perfRow, Status.Perf, UDim2.new(0, 12, 0, 62), UDim2.new(1, -24, 0, 36), 11, "accent")
        perfStatus.TextYAlignment = Enum.TextYAlignment.Top
        statusLabels.Perf = perfStatus
    end
    local perfHint = createLabel(tabFrames.Tweaks, "Medium: shadows and heavy post effects off, half the continuous particles, calm water, quality 5. Low: no particles, lights, haze or reflections, simple meshes, quality 1. Potato: Low plus flat plastic everywhere, no decals or textures, no terrain grass. Off puts every changed value back.", UDim2.new(), UDim2.new(1, -6, 0, 54), 10, "dim")
    perfHint.LayoutOrder = orders.Tweaks()
    perfHint.TextYAlignment = Enum.TextYAlignment.Top

    createSection(tabFrames.Tweaks, orders.Tweaks(), "Movement")
    createToggleRow(tabFrames.Tweaks, orders.Tweaks(), "Custom walk speed", "Holds your Humanoid WalkSpeed at the value below, even if the game resets it; Off gives the old speed back",
        function() return Config.Move.Enabled end,
        function(value) Config.Move.Enabled = value end)
    createSliderRow(tabFrames.Tweaks, orders.Tweaks(), "Walk speed", 16, 300, 1,
        function() return math.clamp(tonumber(Config.Move.WalkSpeed) or 16, 16, 300) end,
        function(value) Config.Move.WalkSpeed = value end,
        function(value) return ("%d studs/s (default 16)"):format(value) end)

    ------------------------------------------------------------------
    -- Profiles: saving, startup and closing
    ------------------------------------------------------------------
    createHeader(tabFrames.Profiles, orders.Profiles(), "Profiles", "Saving, named profiles and what happens when you execute")
    createSection(tabFrames.Profiles, orders.Profiles(), "Saving and profiles")
    do
        local saveInfo = createRow(tabFrames.Profiles, orders.Profiles(), 84)
        createLabel(saveInfo, ("Saving for @%s  (UserId %s)"):format(LocalPlayer.Name, Profiles.id()), UDim2.new(0, 12, 0, 5), UDim2.new(1, -24, 0, 18), 13, "text", true)
        local pathLabel = createLabel(saveInfo, ("%s  |  loaded from: %s"):format(Profiles.path(), Profiles.Source), UDim2.new(0, 12, 0, 24), UDim2.new(1, -24, 0, 26), 10, "dim")
        pathLabel.TextYAlignment = Enum.TextYAlignment.Top
        local saveStatus = createLabel(saveInfo, Status.Save, UDim2.new(0, 12, 0, 52), UDim2.new(1, -24, 0, 28), 11, "accent")
        saveStatus.TextYAlignment = Enum.TextYAlignment.Top
        statusLabels.Save = saveStatus

        createToggleRow(tabFrames.Profiles, orders.Profiles(), "Auto-save changes", "On: every change is written to this account's file. Off: nothing is written until you press Save now",
            function() return Settings.autoSave end,
            function(value)
                Settings.autoSave = value
                Profiles.write()
            end)
        createToggleRow(tabFrames.Profiles, orders.Profiles(), "Profiles also switch features", "Loading a profile turns the Quick switches on or off the way that profile saved them",
            function() return Settings.profileSwitches end,
            function(value) Settings.profileSwitches = value end)

        local resetAt = 0
        local actions = createRow(tabFrames.Profiles, orders.Profiles(), 44)
        createButton(actions, "Save now", UDim2.new(0, 12, 0, 8), UDim2.fromOffset(120, 28), function()
            Profiles.write()
        end, true)
        createButton(actions, "Revert session", UDim2.new(0, 140, 0, 8), UDim2.fromOffset(120, 28), function()
            Profiles.load(Profiles.Boot, "the start of this session")
        end)
        createButton(actions, "Reset defaults", UDim2.new(0, 268, 0, 8), UDim2.fromOffset(120, 28), function()
            if os.clock() - resetAt > 4 then
                resetAt = os.clock()
                setStatus("Save", "press Reset defaults again within 4 seconds to confirm")
                return
            end
            resetAt = 0
            Profiles.load(Profiles.Defaults, "the script defaults")
        end)

        local profileRow = createRow(tabFrames.Profiles, orders.Profiles(), 90)
        createLabel(profileRow, "Named profiles (this account)", UDim2.new(0, 12, 0, 5), UDim2.new(1, -24, 0, 18), 13, "text", true)
        local nameBox = createInput(profileRow, "profile name, up to 40 characters", UDim2.new(0, 12, 0, 28), UDim2.new(1, -24, 0, 26))
        local profileList
        local function refreshProfiles()
            local items = {}
            for _, name in ipairs(Profiles.names()) do
                local entry = Settings.profiles[name]
                local okDate, when = pcall(os.date, "%Y-%m-%d %H:%M", entry.at)
                items[#items + 1] = { key = name, text = ("%s   (%s)"):format(name, okDate and tostring(when) or "?") }
            end
            profileList.setItems(items)
        end
        local deleteAt, deleteName = 0, nil
        createButton(profileRow, "Save as", UDim2.new(0, 12, 0, 60), UDim2.fromOffset(100, 24), function()
            local saved, why = Profiles.saveAs(nameBox.Text)
            if saved then
                nameBox.Text = saved
                refreshProfiles()
                profileList.select(saved)
            else
                setStatus("Save", why)
            end
        end, true)
        createButton(profileRow, "Load", UDim2.new(0, 120, 0, 60), UDim2.fromOffset(100, 24), function()
            local loaded, why = Profiles.loadNamed(nameBox.Text)
            if not loaded then
                setStatus("Save", why)
            end
        end)
        createButton(profileRow, "Delete", UDim2.new(0, 228, 0, 60), UDim2.fromOffset(100, 24), function()
            local name = Profiles.cleanName(nameBox.Text)
            if not name or Settings.profiles[name] == nil then
                setStatus("Save", "pick or type the name of a saved profile")
                return
            end
            if deleteName ~= name or os.clock() - deleteAt > 4 then
                deleteName, deleteAt = name, os.clock()
                setStatus("Save", ("press Delete again within 4 seconds to delete %q"):format(name))
                return
            end
            deleteName = nil
            Profiles.delete(name)
            refreshProfiles()
        end)
        profileList = createList(tabFrames.Profiles, orders.Profiles(), 120, function(key)
            nameBox.Text = key
        end)
        profileList.noSave = true
        refreshProfiles()
        Profiles.Refreshers[#Profiles.Refreshers + 1] = refreshProfiles

        local codeRow = createRow(tabFrames.Profiles, orders.Profiles(), 124)
        createLabel(codeRow, "Share settings between accounts", UDim2.new(0, 12, 0, 5), UDim2.new(1, -24, 0, 18), 13, "text", true)
        local codeBox = createInput(codeRow, "settings code: press Make code, or paste one here", UDim2.new(0, 12, 0, 28), UDim2.new(1, -24, 0, 26))
        createButton(codeRow, "Make code", UDim2.new(0, 12, 0, 60), UDim2.fromOffset(110, 24), function()
            local code = Profiles.exportCode()
            codeBox.Text = code
            local clip = (type(setclipboard) == "function" and setclipboard) or (type(toclipboard) == "function" and toclipboard) or nil
            local copied = clip ~= nil and pcall(clip, code)
            setStatus("Save", copied and "code copied to the clipboard" or "code is in the box: select it and copy it by hand")
        end, true)
        createButton(codeRow, "Import code", UDim2.new(0, 130, 0, 60), UDim2.fromOffset(110, 24), function()
            local ok, why = Profiles.importCode(codeBox.Text)
            if not ok then
                setStatus("Save", why)
            end
        end)
        local idBox = createInput(codeRow, "UserId of your other account", UDim2.new(0, 12, 0, 92), UDim2.fromOffset(230, 24))
        createButton(codeRow, "Copy its settings", UDim2.new(0, 250, 0, 92), UDim2.fromOffset(136, 24), function()
            local ok, why = Profiles.importAccount(idBox.Text)
            if ok then
                refreshProfiles()
            else
                setStatus("Save", why)
            end
        end)

        -- After a load: theme, images and every row are repainted from the new values.
        Profiles.afterLoad = function()
            local preset = presetByName(Settings.theme) or Presets[1]
            Settings.theme = preset.name
            loadTheme()
            Images.bg, Images.banner = nil, nil
            applyImages()
            applyTheme()
            restoreImage("bg")
            restoreImage("banner")
            if rarityButton then
                rarityButton.Text = Config.Fuse.MaterialMaxRarity
            end
            for _, refresh in ipairs(Profiles.Refreshers) do
                pcall(refresh)
            end
        end
    end
    local saveHint = createLabel(tabFrames.Profiles, "Each Roblox account keeps its own file in the ABSHub/accounts folder, so two accounts on one PC never overwrite each other. A profile stores the theme, images, Anti AFK, the Quick switch memory and every panel option; loading one applies it at once. With Auto-save off, nothing is written until Save now, Save as, or Auto-save is switched back on. Revert session returns to what was loaded when the script started.", UDim2.new(), UDim2.new(1, -6, 0, 68), 10, "dim")
    saveHint.LayoutOrder = orders.Profiles()
    saveHint.TextYAlignment = Enum.TextYAlignment.Top

    createSection(tabFrames.Profiles, orders.Profiles(), "Session")
    createToggleRow(tabFrames.Profiles, orders.Profiles(), "Restore Quick switches", "When you execute the script, switch back on the Quick switches that were on last time",
        function() return Settings.restoreSwitches end,
        function(value) Settings.restoreSwitches = value end)

    local stopRow = createRow(tabFrames.Profiles, orders.Profiles(), 46)
    createLabel(stopRow, "Stop everything and close", UDim2.new(0, 12, 0, 0), UDim2.new(0.6, 0, 1, 0), 13, "text", true)
    createButton(stopRow, "Close", UDim2.new(1, -80, 0.5, -12), UDim2.fromOffset(70, 24), function()
        if env.ABS_Instance then
            env.ABS_Instance.Stop()
        end
    end, true)

    showTab("Farm")
    applyImages()
    applyTheme()
    restoreImage("bg")
    restoreImage("banner")

    table.insert(Runner.Connections, LocalPlayer:GetAttributeChangedSignal("CurrentWorld"):Connect(function()
        if tabFrames.Farm.Visible then
            refreshMobs()
        end
        if tabFrames.Star.Visible then
            refreshStars()
        end
    end))

    table.insert(Runner.Connections, UserInputService.InputBegan:Connect(function(input, processed)
        if processed or Runner.Stopped then
            return
        end
        if input.KeyCode == Config.PanelHotkey then
            window.Visible = not window.Visible
        end
    end))
end

----------------------------------------------------------------------
-- Anti AFK: Roblox kicks a player who sends no input for about 20 minutes. LocalPlayer.Idled fires when it
-- considers you idle; a VirtualUser click answers it. A timer pulse every 4 minutes covers a missed event.
----------------------------------------------------------------------
local AntiAfk = { Pulses = 0, LastPulse = 0, Warned = false }

local function antiAfkPulse(why)
    local ok, err = pcall(function()
        local virtualUser = game:GetService("VirtualUser")
        virtualUser:CaptureController()
        virtualUser:ClickButton2(Vector2.new())
    end)
    if ok then
        AntiAfk.Pulses += 1
        AntiAfk.LastPulse = os.clock()
        if AntiAfk.Pulses <= 2 or AntiAfk.Pulses % 10 == 0 then
            note(("anti-AFK pulse #%d (%s)"):format(AntiAfk.Pulses, why))
        end
    elseif not AntiAfk.Warned then
        AntiAfk.Warned = true
        warn("[ABS] anti-AFK pulse failed (VirtualUser unavailable in this executor?): " .. tostring(err))
    end
end

local function startAntiAfk()
    AntiAfk.LastPulse = os.clock()
    table.insert(Runner.Connections, LocalPlayer.Idled:Connect(function()
        if Settings.antiAfk and not Runner.Stopped then
            antiAfkPulse("idled")
        end
    end))
    task.spawn(function()
        while not Runner.Stopped do
            task.wait(30)
            if Settings.antiAfk and not Runner.Stopped and os.clock() - AntiAfk.LastPulse >= 240 then
                antiAfkPulse("timer")
            end
        end
    end)
end

-- Switch back on what the user had on last time (read from the settings file by loadSettings).
local function restoreQuickSwitches()
    if not Settings.restoreSwitches then
        return
    end
    for _, name in ipairs({ "Farm", "Hatch", "Click", "Trial", "Equip", "Fuse" }) do
        if Settings.switches[name] == true and Features[name] and not Runner.Running[name] then
            note("restoring Quick switch: " .. name)
            startFeature(name)
        end
    end
end

----------------------------------------------------------------------
-- Lifecycle: failed init and normal shutdown share this one path
----------------------------------------------------------------------
local function stop()
    Runner.Stopped = true
    for name in pairs(Runner.Running) do
        Runner.Running[name] = false
    end
    for _, connection in ipairs(Runner.Connections) do
        connection:Disconnect()
    end
    table.clear(Runner.Connections)
    table.clear(statusLabels)
    syncToggles = function() end
    SliderDrag.active = nil
    if Panel.Gui then
        Panel.Gui:Destroy()
        Panel.Gui = nil
    end
    Move.release()
    Perf.shutdown()
    note("stopped")
end

env.ABS_Instance = { Stop = stop }

local okBuild, buildError = pcall(buildPanel)
if not okBuild then
    warn("[ABS] panel failed to build: " .. tostring(buildError))
    stop()
    return
end

startAntiAfk()
table.insert(Runner.Connections, game:GetService("RunService").Heartbeat:Connect(function()
    local ok, err = pcall(Move.step)
    if not ok then
        Move.Errors += 1
        if Move.Errors == 1 or Move.Errors % 300 == 0 then
            warn(("[ABS] walk speed step failed (x%d): %s"):format(Move.Errors, tostring(err)))
        end
    end
end))
if Perf.Presets[Config.Performance.Mode] ~= nil then
    task.spawn(function()
        local waited = 0
        while env.ABS_PerfRestoring and waited < 15 and not Runner.Stopped do
            task.wait(0.25)
            waited += 0.25
        end
        if not Runner.Stopped and Perf.Presets[Config.Performance.Mode] ~= nil then
            Perf.setMode(Config.Performance.Mode)
        end
    end)
end
restoreQuickSwitches()
note("panel ready. RightShift shows or hides it.")
