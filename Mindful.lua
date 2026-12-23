-- Every spell in this client's Spell.dbc (patch-Z) that takes control of a player, by ID.
-- Left out: vehicles and things you control yourself, hunter taming, Enslave Demon, quest charms, test spells.
local AURAS = {
    [605] = true, -- Mind Control
    [785] = true, -- True Fulfillment
    [3442] = true, -- Enslave
    [7621] = true, -- Arugal's Curse
    [7645] = true, -- Dominate Mind
    [11446] = true, -- Mind Control
    [12888] = true, -- Cause Insanity
    [13181] = true, -- Gnomish Mind Control Cap
    [14515] = true, -- Dominate Mind
    [15859] = true, -- Dominate Mind
    [17244] = true, -- Possess
    [17405] = true, -- Domination
    [19469] = true, -- Poison Mind
    [20604] = true, -- Dominate Mind
    [20668] = true, -- Sleepwalk
    [20740] = true, -- Dominate Mind
    [22667] = true, -- Shadow Command
    [23174] = true, -- Chromatic Mutation
    [24178] = true, -- Will of Hakkar
    [24261] = true, -- Brain Wash
    [24327] = true, -- Cause Insanity
    [25772] = true, -- Mental Domination
    [25806] = true, -- Creature of Nightmare
    [26079] = true, -- Cause Insanity
    [26195] = true, -- Whisperings of C'Thun
    [26197] = true, -- Whisperings of C'Thun
    [26198] = true, -- Whisperings of C'Thun
    [26258] = true, -- Whisperings of C'Thun
    [26259] = true, -- Whisperings of C'Thun
    [26740] = true, -- Gnomish Mind Control Cap
    [28225] = true, -- AE Charm
    [28410] = true, -- Chains of Kel'Thuzad
    [29546] = true, -- Oath of Fealty
    [30923] = true, -- Domination
    [31988] = true, -- Enslave Humanoid
    [32830] = true, -- Possess
    [33384] = true, -- Mass Charm
    [33502] = true, -- Brain Wash
    [33684] = true, -- Incite Chaos
    [35120] = true, -- Charm
    [35280] = true, -- Domination
    [36145] = true, -- Chains of Naberius
    [36797] = true, -- Mind Control
    [36866] = true, -- Domination
    [37122] = true, -- Domination
    [37135] = true, -- Domination
    [37162] = true, -- Domination
    [37749] = true, -- Consuming Madness
    [38511] = true, -- Persuasion
    [38626] = true, -- Domination
    [39019] = true, -- Complete Domination
    [41345] = true, -- Infatuation
    [43361] = true, -- Domesticate
    [43550] = true, -- Mind Control
    [45717] = true, -- Fog of Corruption
    [46427] = true, -- Domination
    [51503] = true, -- Domination
    [53070] = true, -- Worgen's Command
    [63042] = true, -- Dominate Mind
    [63120] = true, -- Insane
    [63713] = true, -- Dominate Mind
    [67229] = true, -- Mind Control
    [70923] = true, -- Uncontrollable Frenzy
    [71289] = true, -- Dominate Mind
}
-- Casts that apply one of the auras above under a different ID. Only the combat log sees these.
local CASTS = {
    [28408] = true, -- Chains of Kel'Thuzad
    [31990] = true, -- Enslave Humanoid
    [33676] = true, -- Incite Chaos
    [36146] = true, -- Chains of Naberius
    [45714] = true, -- Fog of Corruption
}
local SLOTS = { 16, 17, 18 } -- main hand, off hand, ranged
local HUNTER_SLOTS = { 18, 16, 17 } -- if bag space is short, a hunter's ranged weapon matters most
local NOT_A_WEAPON = { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true, INVTYPE_RELIC = true }
local YELL = "I am mind controlled, crowd control me!"
local MAX_TRIES = 5 -- equip attempts per weapon, one second apart

local tries = {}
local nextTry = 0
local gone = {} -- slots seen empty, so the weapon really did come off
local controlled, warnedFull = false, false
local testUntil = 0
local castUntil = 0 -- the combat log can report a control before the aura shows

local function say(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff88ccffMindful:|r " .. msg)
end

local function hasControlAura(filter)
    for i = 1, 40 do
        local name, _, _, _, _, _, _, caster, _, _, id = UnitAura("player", i, filter)
        if not name then return false end
        -- casting Mind Control leaves the same ID on yourself; a boss often has no unit (caster is nil)
        if AURAS[id] and caster ~= "player" then return true end
    end
    return false
end

local function isControlled()
    if GetTime() < testUntil or GetTime() < castUntil then return true end
    -- catches controls that are missing from the list
    if UnitIsCharmed("player") and not UnitInVehicle("player") then return true end
    return hasControlAura("HARMFUL") or hasControlAura("HELPFUL")
end

-- Runs on every timer tick and aura change while controlled: build no tables here.
local function unequip()
    -- the current bag and how many of its free slots are still unused; counted only once needed
    local bag, free = -1, 0
    local order = select(2, UnitClass("player")) == "HUNTER" and HUNTER_SLOTS or SLOTS
    for _, slot in ipairs(order) do
        local link = GetInventoryItemLink("player", slot)
        if link and not IsInventoryItemLocked(slot) and not NOT_A_WEAPON[select(9, GetItemInfo(link))] then
            while free == 0 and bag < NUM_BAG_SLOTS do
                bag = bag + 1
                local count, family = GetContainerNumFreeSlots(bag)
                -- ordinary bags only: quivers, soul bags etc. cannot hold weapons
                if family == 0 then free = count end
            end
            if free > 0 then
                free = free - 1
                MindfulDB[slot] = link -- saved, so a disconnect does not lose it
                ClearCursor()
                PickupInventoryItem(slot)
                if bag == 0 then
                    PutItemInBackpack()
                else
                    PutItemInBag(ContainerIDToInventoryID(bag))
                end
                ClearCursor()
            elseif not warnedFull then
                warnedFull = true
                say("Bags are full, could not remove " .. link)
            end
        end
    end
end

-- Returns an unlocked bag position holding exactly this item, or nil plus true if it is only locked.
local function findInBags(link)
    local locked = false
    for bag = 0, NUM_BAG_SLOTS do
        for slot = 1, GetContainerNumSlots(bag) do
            if GetContainerItemLink(bag, slot) == link then
                if select(3, GetContainerItemInfo(bag, slot)) then
                    locked = true
                else
                    return bag, slot
                end
            end
        end
    end
    return nil, locked
end

local function reequip()
    for _, slot in ipairs(SLOTS) do
        local link = MindfulDB[slot]
        -- a locked slot means a move is still on its way to the server
        if link and not IsInventoryItemLocked(slot) then
            local worn = GetInventoryItemLink("player", slot)
            if worn then
                if worn == link then
                    say((gone[slot] and "Re-equipped " or "Could not remove ") .. link)
                end
                gone[slot] = nil
                MindfulDB[slot] = nil -- it is back, or you put something else there
            else
                gone[slot] = true
                local bag, bagSlot = findInBags(link)
                local locked = not bag and bagSlot -- a move in flight is not an attempt
                if not locked and (tries[slot] or 0) >= MAX_TRIES then
                    MindfulDB[slot] = nil
                    say("Could not re-equip " .. link .. ", please do it by hand.")
                elseif not locked then
                    tries[slot] = (tries[slot] or 0) + 1
                    if bag then
                        -- the server may refuse (stunned, weapon swap cooldown): try again next time
                        ClearCursor()
                        PickupContainerItem(bag, bagSlot)
                        EquipCursorItem(slot)
                        ClearCursor()
                    end
                end
            end
        end
    end
end

local function takeControl()
    if not controlled then
        controlled, warnedFull = true, false
        wipe(tries)
        wipe(gone)
        say("Mind controlled, putting weapons away.")
        SendChatMessage((GetTime() < testUntil and "[test] " or "") .. YELL, "YELL")
    end
    unequip()
end

local function update()
    if isControlled() then
        takeControl()
    else
        controlled = false
        -- the dead and the casting cannot equip; a pending spell cursor would be cast on the weapon
        if next(MindfulDB) and GetTime() >= nextTry and not UnitIsDeadOrGhost("player") and not SpellIsTargeting()
            and not UnitCastingInfo("player") and not UnitChannelInfo("player") then
            nextTry = GetTime() + 1
            reequip()
        end
    end
end

local frame = CreateFrame("Frame")
local elapsed = 0

frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, unit, ...)
    if event == "PLAYER_LOGIN" then
        MindfulDB = MindfulDB or {}
        self:RegisterEvent("UNIT_AURA")
        self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
        self:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed < 0.5 then return end
            elapsed = 0
            update()
        end)
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        -- unit is the timestamp here. Acting on the cast moves the weapons before the control takes hold.
        local kind, source, _, _, dest, _, _, id = ...
        if (kind == "SPELL_CAST_SUCCESS" or kind == "SPELL_AURA_APPLIED") and (AURAS[id] or CASTS[id])
            and dest == UnitGUID("player") and source ~= dest then
            castUntil = GetTime() + 1
            takeControl()
        end
    elseif unit == "player" and isControlled() then
        takeControl() -- react at once; restoring is left to the timer above
    end
end)

SLASH_MINDFUL1 = "/mindful"
SlashCmdList.MINDFUL = function(input)
    local command, seconds = input:lower():match("^%s*(%S*)%s*(%S*)")
    if command == "test" then
        seconds = tonumber(seconds) or 5
        testUntil = GetTime() + seconds
        say("Simulating mind control for " .. seconds .. " seconds.")
        update()
    else
        say("/mindful test [seconds] - simulate a mind control")
    end
end
