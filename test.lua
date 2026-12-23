-- Offline self-check (not loaded by the game): lua5.1 test.lua
-- Fakes the item API, including server lag: a moved item stays put and locked until the next tick.
local dir = arg[0]:match("^(.*/)") or ""
local W -- the fake world

local function reset(opts)
    W = { time = 100, inv = {}, bags = {}, sizes = {}, family = {}, locked = {}, pending = {},
          debuffs = {}, buffs = {}, chat = {}, yells = {}, class = opts.class or "WARRIOR" }
    for bag = 0, 4 do W.bags[bag], W.sizes[bag], W.family[bag] = {}, 0, 0 end
    W.sizes[0] = opts.free or 16
    for slot, item in pairs(opts.inv) do W.inv[slot] = item end
    MindfulDB = opts.db
end

local TYPES = { shield = "INVTYPE_SHIELD", libram = "INVTYPE_RELIC" }
NUM_BAG_SLOTS = 4
SlashCmdList = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) W.chat[#W.chat + 1] = m end }
function wipe(t) for k in pairs(t) do t[k] = nil end end
function GetTime() return W.time end
function GetItemInfo(link) return link, link, 1, 1, 1, "", "", 1, TYPES[link] or "INVTYPE_WEAPON" end
function UnitGUID() return "me" end
function UnitClass() return "x", W.class end
function UnitIsCharmed() return W.charmed end
function UnitInVehicle() return W.vehicle end
function UnitIsDeadOrGhost() return W.dead end
function UnitAura(_, i, filter)
    local a = (filter == "HELPFUL" and W.buffs or W.debuffs)[i]
    if a then return "aura", "", "", 0, "", 0, 0, a.caster, nil, nil, a.id end
end
function SpellIsTargeting() return false end
function SendChatMessage(msg, channel) W.yells[#W.yells + 1] = channel .. " " .. msg end
function UnitCastingInfo() return W.casting end
function UnitChannelInfo() return W.channeling end
function GetInventoryItemLink(_, slot) return W.inv[slot] end
function IsInventoryItemLocked(slot) return W.locked["i" .. slot] end
function GetContainerNumSlots(bag) return W.sizes[bag] end
function GetContainerItemLink(bag, slot) return W.bags[bag][slot] end
function GetContainerItemInfo(bag, slot) return "icon", 1, W.locked["b" .. bag .. "." .. slot] end
function GetContainerNumFreeSlots(bag)
    local n = 0
    for s = 1, W.sizes[bag] do if not W.bags[bag][s] then n = n + 1 end end
    return n, W.family[bag]
end

function ClearCursor() W.cursor = nil end
function PickupInventoryItem(slot) W.cursor = { inv = slot } end
function PickupContainerItem(bag, slot) W.cursor = { bag = bag, slot = slot } end
function ContainerIDToInventoryID(bag) return 19 + bag end
local function store(bag)
    local from = W.cursor.inv
    W.cursor = nil
    W.locked["i" .. from] = true
    W.pending[#W.pending + 1] = function()
        W.locked["i" .. from] = nil
        for s = 1, W.sizes[bag] do
            if not W.bags[bag][s] then W.bags[bag][s], W.inv[from] = W.inv[from], nil return end
        end
    end
end
function PutItemInBackpack() store(0) end
function PutItemInBag(id) store(id - 19) end
function EquipCursorItem(to)
    local bag, slot = W.cursor.bag, W.cursor.slot
    local key = "b" .. bag .. "." .. slot
    W.cursor = nil
    W.locked[key] = true
    W.pending[#W.pending + 1] = function()
        W.locked[key] = nil
        -- what a real server turns down
        if W.casting or W.stunned or (W.combat and W.time - (W.swapped or 0) < 1.5) then return end
        W.swapped = W.time
        W.inv[to], W.bags[bag][slot] = W.bags[bag][slot], W.inv[to]
    end
end

local frame
function CreateFrame()
    frame = { scripts = {}, RegisterEvent = function() end,
              SetScript = function(self, k, f) self.scripts[k] = f end }
    return frame
end

local function load(opts)
    reset(opts)
    assert(loadfile(dir .. "Mindful.lua"))()
    frame.scripts.OnEvent(frame, "PLAYER_LOGIN")
end

local function tick(n)
    for _ = 1, n or 1 do
        local pending = W.pending
        W.pending = {}
        for _, f in ipairs(pending) do f() end
        W.time = W.time + 0.5
        frame.scripts.OnUpdate(frame, 0.5)
    end
end

local function worn(a, b, c)
    assert(W.inv[16] == a and W.inv[17] == b and W.inv[18] == c,
        ("worn: %s %s %s"):format(tostring(W.inv[16]), tostring(W.inv[17]), tostring(W.inv[18])))
end

-- the command removes weapons, then gives them back
load{ inv = { [16] = "axe", [17] = "mace", [18] = "gun" } }
SlashCmdList.MINDFUL("test 3")
tick(2)
worn()
tick(10)
worn("axe", "mace", "gun")
assert(not next(MindfulDB))

-- shields and relics stay on
load{ inv = { [16] = "sword", [17] = "shield", [18] = "libram" } }
SlashCmdList.MINDFUL("test")
tick(2)
worn(nil, "shield", "libram")

-- two identical daggers both come back
load{ inv = { [16] = "dagger", [17] = "dagger" } }
SlashCmdList.MINDFUL("test 1")
tick(8)
worn("dagger", "dagger")

-- one free slot plus a quiver: the hunter's bow goes, nothing enters the quiver
load{ class = "HUNTER", free = 1, inv = { [16] = "axe", [18] = "bow" } }
W.sizes[1], W.family[1] = 16, 1
SlashCmdList.MINDFUL("test 1")
tick(1)
worn("axe", nil, nil)
assert(W.bags[0][1] == "bow" and not next(W.bags[1]))

-- control ends before the server confirmed the removal: nothing is forgotten
load{ inv = { [16] = "axe" } }
SlashCmdList.MINDFUL("test 0.1")
W.time = W.time + 1
frame.scripts.OnUpdate(frame, 0.5)
assert(MindfulDB[16] == "axe")
tick(4)
worn("axe")

-- only listed IDs from someone else count, as buff or debuff; the charm flag counts outside vehicles
local cases = {
    { "boss debuff, no caster unit", true,  debuff = { id = 71289 } },
    { "listed buff",                 true,  buff = { id = 63120 } },
    { "someone's Mind Control",      true,  debuff = { id = 605, caster = "boss1" } },
    { "your own Mind Control",       false, debuff = { id = 605, caster = "player" } },
    { "same name, not a control",    false, debuff = { id = 45112 } },
    { "charm flag",                  true,  charmed = true },
    { "vehicle",                     false, charmed = true, vehicle = true },
}
for _, c in ipairs(cases) do
    load{ inv = { [16] = "axe" } }
    W.debuffs[1], W.buffs[1], W.charmed, W.vehicle = c.debuff, c.buff, c.charmed, c.vehicle
    tick(2)
    assert((W.inv[16] == nil) == c[2], c[1])
end

-- dead: wait; controlled again before restoring: keep the memory
load{ inv = { [16] = "axe" } }
W.charmed = true
tick(2)
W.charmed, W.dead = false, true
tick(30)
W.charmed = true
tick(2)
W.charmed, W.dead = false, false
tick(3)
worn("axe")

-- after a reload the saved weapon is restored; a sold one is given up on
load{ inv = {}, db = { [16] = "axe", [17] = "sold" } }
W.bags[0][1] = "axe"
tick(30)
worn("axe")
assert(not next(MindfulDB))

-- casting long after the control, then the in-combat swap cooldown: nothing is given up
for _, state in ipairs{ "casting", "channeling" } do
    load{ inv = { [16] = "axe", [17] = "mace", [18] = "gun" } }
    W.combat = true
    SlashCmdList.MINDFUL("test 1")
    W[state] = true
    tick(60)
    assert(MindfulDB[16] == "axe", state)
    W[state] = nil
    tick(20)
    worn("axe", "mace", "gun")
    assert(not next(MindfulDB))
end

-- refused equips: five attempts, a second apart, then give up
load{ inv = {}, db = { [16] = "axe" } }
W.bags[0][1], W.stunned = "axe", true
local equip, attempts = EquipCursorItem, {}
EquipCursorItem = function(to) attempts[#attempts + 1] = W.time; equip(to) end
tick(30)
EquipCursorItem = equip
assert(#attempts == 5 and not next(MindfulDB), #attempts)
for i = 2, 5 do assert(attempts[i] - attempts[i - 1] == 1) end
assert(W.chat[#W.chat]:find("Could not re%-equip axe"), W.chat[#W.chat])

-- one yell per control, marked when it is only a test
load{ inv = { [16] = "axe" } }
SlashCmdList.MINDFUL("test 3")
tick(10)
assert(#W.yells == 1 and W.yells[1]:find("^YELL %[test%] "), W.yells[1])
W.charmed = true
tick(5)
assert(#W.yells == 2 and not W.yells[2]:find("test"), W.yells[2])

-- free slots are used across bags in order, skipping special ones
load{ free = 1, inv = { [16] = "axe", [17] = "mace", [18] = "gun" } }
W.sizes[1], W.sizes[2], W.family[2], W.sizes[3] = 1, 4, 1, 1
SlashCmdList.MINDFUL("test 1")
tick(1)
worn()
assert(W.bags[0][1] == "axe" and W.bags[1][1] == "mace" and W.bags[3][1] == "gun" and not next(W.bags[2]))

-- full bags: the weapon stays on, with one warning per control
load{ free = 0, inv = { [16] = "axe", [17] = "mace" } }
SlashCmdList.MINDFUL("test 3")
tick(4)
worn("axe", "mace")
local warnings = 0
for _, m in ipairs(W.chat) do if m:find("Bags are full") then warnings = warnings + 1 end end
assert(warnings == 1, warnings)

-- your own aura change reacts at once, without waiting for the timer; other units are ignored
load{ inv = { [16] = "axe" } }
W.charmed = true
frame.scripts.OnEvent(frame, "UNIT_AURA", "target")
assert(#W.yells == 0)
frame.scripts.OnEvent(frame, "UNIT_AURA", "player")
assert(#W.yells == 1 and W.locked.i16)

-- the combat log removes the weapon before any aura shows; your own cast and other targets do not
local function log(kind, source, dest, id)
    frame.scripts.OnEvent(frame, "COMBAT_LOG_EVENT_UNFILTERED", 1, kind, source, "", 0, dest, "", 0, id)
end
load{ inv = { [16] = "axe" } }
log("SPELL_CAST_SUCCESS", "me", "me", 605)
log("SPELL_CAST_SUCCESS", "boss", "other", 71289)
log("SPELL_CAST_SUCCESS", "boss", "me", 45112)
assert(#W.yells == 0)
log("SPELL_CAST_SUCCESS", "boss", "me", 71289)
assert(W.locked.i16 and #W.yells == 1)
tick(10)
worn("axe")
assert(W.chat[#W.chat]:find("Re%-equipped"))

load{ inv = { [16] = "axe" } }
log("SPELL_CAST_SUCCESS", "boss", "me", 28408)
assert(W.locked.i16)

-- a removal the server turns down is reported as such
load{ inv = { [16] = "axe" } }
local put = PutItemInBackpack
PutItemInBackpack = ClearCursor
SlashCmdList.MINDFUL("test 1")
tick(8)
PutItemInBackpack = put
assert(W.chat[#W.chat]:find("Could not remove axe"), W.chat[#W.chat])

print("all checks passed")
