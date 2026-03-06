-- ============================================================
--  OCB Instant Cast — OCB_InstantCast.lua
--
--  Drives OpulentCastingBars' school-themed bar for instant-cast
--  spells. OCB normally only activates on UNIT_SPELLCAST_START
--  (spells with a real cast time). Instant casts have no START
--  event — they fire UNIT_SPELLCAST_SUCCEEDED directly — so OCB
--  never shows for them without this addon.
--
--  Instant-cast detection is ported from Frogski's Instant Cast
--  Bar (https://www.curseforge.com/members/frogski/projects) with
--  credit to Frogski. Only the detection logic is used; all UI
--  rendering is handled by OpulentCastingBars itself.
-- ============================================================

-- ============================================================
--  API CACHE  (avoid repeated table traversal on every spell event)
-- ============================================================
local _GetSpellInfo = C_Spell and C_Spell.GetSpellInfo
local _GetSpellGCD  = GetSpellBaseCooldown

-- ============================================================
--  PUBLIC NAMESPACE  (read by OCB Options panel)
-- ============================================================
OCBInstantCast = {}

-- ============================================================
--  HELPERS
-- ============================================================

local function IsDruidFlightForm()
    local _, class = UnitClass("player")
    if class ~= "DRUID" then return false end
    if GetShapeshiftForm() ~= 3 then return false end
    return IsFlying and IsFlying() or false
end

local function IsPlayerCastingOrChanneling()
    local name, _, _, startTime, endTime = UnitCastingInfo("player")
    if not name then
        name, _, _, startTime, endTime = UnitChannelInfo("player")
    end
    return name and startTime and endTime and endTime > startTime
end

local function ApplyHasteToGCD(base)
    return math.max(base / (1 + (GetHaste() or 0) / 100), 1.0)
end

-- ============================================================
--  SAVEDVARIABLES  (spell-specific GCD overrides)
--
--    base = 0   → suppress bar for this spell
--    base = 1.0 → 1-second GCD base
--    base = 1.5 → 1.5-second GCD base (standard)
-- ============================================================

OCBInstantCastDB = OCBInstantCastDB or {}

-- Canonical defaults — also used by Reset()
local DEFAULT_OVERRIDES = {
    [188196] = { base = 1.5 },  -- Lightning Bolt (Shaman)
    [768]    = { base = 1.0 },  -- Cat Form (Druid)
    [452201] = { base = 1.5 },  -- Tempest (Shaman)
}

local DB  -- assigned after PLAYER_LOGIN so all reads go through one ref

local function InitDB()
    OCBInstantCastDB.overrides                   = OCBInstantCastDB.overrides or {}
    OCBInstantCastDB.enabled                     = (OCBInstantCastDB.enabled ~= false)  -- default true
    OCBInstantCastDB.disableWhileMounted         = OCBInstantCastDB.disableWhileMounted or false
    OCBInstantCastDB.disableWhileDruidFlightForm = OCBInstantCastDB.disableWhileDruidFlightForm or false
end

local function SeedDefaults()
    InitDB()
    if next(OCBInstantCastDB.overrides) == nil then
        for id, v in pairs(DEFAULT_OVERRIDES) do
            OCBInstantCastDB.overrides[id] = { base = v.base }
        end
    end
    DB = OCBInstantCastDB
end

function OCBInstantCast.Reset()
    OCBInstantCastDB.enabled                     = true
    OCBInstantCastDB.disableWhileMounted         = false
    OCBInstantCastDB.disableWhileDruidFlightForm = false
    OCBInstantCastDB.overrides = {}
    for id, v in pairs(DEFAULT_OVERRIDES) do
        OCBInstantCastDB.overrides[id] = { base = v.base }
    end
    DB = OCBInstantCastDB
    if SCB and SCB.Profiles and SCB.Profiles.SaveCurrent then
        SCB.Profiles:SaveCurrent()
    end
    print("|cff00CCFFOpulent Casting Bars|r — Instant Cast settings reset to defaults.")
end

-- ============================================================
--  INSTANT CAST DETECTION
--
--  1. Check saved overrides (handles non-standard GCDs and suppressions).
--  2. castTime == 0 via C_Spell confirms the spell is truly instant.
--  3. GetSpellBaseCooldown returns the GCD bucket in ms.
-- ============================================================

local function GetInstantCastData(spellID)
    -- 1) Manual override (no API call needed for the base value)
    local ow = DB.overrides[spellID]
    if ow then
        local base = tonumber(ow.base) or 0
        if base <= 0 then return nil, nil end
        local info = _GetSpellInfo and _GetSpellInfo(spellID)
        return base, (info and info.name) or ""
    end

    -- 2) Verify instant via cast time
    local info = _GetSpellInfo and _GetSpellInfo(spellID)
    if not info or info.castTime ~= 0 then return nil, nil end

    -- 3) GCD bucket
    local _, gcdMS = _GetSpellGCD(spellID)
    if not gcdMS or gcdMS <= 0 then return nil, nil end

    return gcdMS / 1000, info.name or ""
end

-- ============================================================
--  SPELL EVENT HANDLER
-- ============================================================

local _lastWasRealCast = false

local RETRIGGER_AT  = 0.80
local _barStartTime = nil
local _barDuration  = nil

local function OnInstantCast(spellID)
    if not (SCB and SCB.Bar and SCB.Schools) then return end  -- SCB is OCB's internal namespace
    if DB.enabled == false then return end
    if DB.disableWhileMounted and IsMounted() then return end
    if DB.disableWhileDruidFlightForm and IsDruidFlightForm() then return end
    if IsPlayerCastingOrChanneling() then return end

    -- Retrigger guard: ignore rapid re-fires inside the same GCD window
    if _barStartTime and _barDuration then
        if (GetTime() - _barStartTime) < (_barDuration * RETRIGGER_AT) then return end
    end

    local base, name = GetInstantCastData(spellID)
    if not base then return end

    local duration = ApplyHasteToGCD(base)
    local school   = SCB.Schools:DetectFromSpell(spellID)
                  or SCB.Config:Get("defaultSchool") or "neutral"

    _barStartTime = GetTime()
    _barDuration  = duration
    SCB.Bar:StartCast(name, duration, school, false)
end

local ev = CreateFrame("Frame")
ev:RegisterUnitEvent("UNIT_SPELLCAST_START",         "player")
ev:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED",     "player")
ev:SetScript("OnEvent", function(_, event, _, _, spellID)
    if event == "UNIT_SPELLCAST_START" then
        local name, _, _, startTime, endTime = UnitCastingInfo("player")
        _lastWasRealCast = (name and startTime and endTime and endTime > startTime) and true or false
        _barStartTime, _barDuration = nil, nil
        return
    end

    if event == "UNIT_SPELLCAST_CHANNEL_START" then
        _lastWasRealCast = true
        _barStartTime, _barDuration = nil, nil
        return
    end

    -- UNIT_SPELLCAST_SUCCEEDED
    if _lastWasRealCast then
        _lastWasRealCast = false
        return
    end
    _lastWasRealCast = false
    OnInstantCast(spellID)
end)

-- ============================================================
--  INIT
-- ============================================================

local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        SeedDefaults()
        print("|cff00CCFFOpulent Casting Bars|r — Instant Cast module loaded.")
    end
end)
