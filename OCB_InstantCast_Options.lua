-- ============================================================
--  OCB Instant Cast — Options sub-panel
--
--  Registers a child panel under "Opulent Casting Bars" in the
--  WoW Settings screen. Only runs if this module is loaded.
--
--  Timing: OpulentCastingBars is listed as a Dependency, so its
--  files load (and its PLAYER_LOGIN handler fires) before ours.
--  SCB.Options.category is therefore already set when BuildPanel()
--  is called.
-- ============================================================

-- ============================================================
--  LOCAL HELPERS  (mirrors of the main Options.lua helpers)
-- ============================================================
local _cbN = 0
local function MakeCheck(parent, label, yOff, checked)
    _cbN = _cbN + 1
    local btn = CreateFrame("CheckButton", "OCBICChk".._cbN, parent)
    btn:SetSize(20, 20)
    btn:SetPoint("TOPLEFT", 20, yOff)

    local norm = btn:CreateTexture(nil, "BACKGROUND")
    norm:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
    norm:SetAllPoints() ; btn:SetNormalTexture(norm)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Buttons\\UI-CheckBox-Highlight")
    hl:SetAllPoints() ; hl:SetBlendMode("ADD") ; btn:SetHighlightTexture(hl)

    local chk = btn:CreateTexture(nil, "ARTWORK")
    chk:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    chk:SetAllPoints() ; btn:SetCheckedTexture(chk)

    local dis = btn:CreateTexture(nil, "ARTWORK")
    dis:SetTexture("Interface\\Buttons\\UI-CheckBox-Check-Disabled")
    dis:SetAllPoints() ; btn:SetDisabledCheckedTexture(dis)

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", btn, "RIGHT", 4, 0) ; fs:SetText(label)
    btn.labelText = fs ; btn:SetChecked(checked)
    return btn
end

local function MakeSectionLabel(parent, text, yOff)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("TOPLEFT", 14, yOff) ; fs:SetText(text) ; return fs
end

local _ddN = 0
local function MakeDropdown(parent, options, currentKey, xOff, yOff, width, onChange)
    _ddN = _ddN + 1
    local function GetLabel(k)
        for _, o in ipairs(options) do if o.key == k then return o.label end end
        return k
    end
    local dd = CreateFrame("Frame", "OCBICDrop".._ddN, parent, "UIDropDownMenuTemplate")
    dd:SetPoint("TOPLEFT", xOff - 16, yOff + 4)  -- UIDropDownMenu has 16px internal left padding
    UIDropDownMenu_SetWidth(dd, width)
    UIDropDownMenu_SetText(dd, GetLabel(currentKey))
    UIDropDownMenu_Initialize(dd, function(self, level)
        for _, opt in ipairs(options) do
            local info = UIDropDownMenu_CreateInfo()
            info.text    = opt.label
            info.value   = opt.key
            info.checked = (UIDropDownMenu_GetSelectedValue(dd) == opt.key)
            info.func    = function(btn)
                UIDropDownMenu_SetSelectedValue(dd, btn.value)
                UIDropDownMenu_SetText(dd, btn:GetText())
                onChange(btn.value)
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    UIDropDownMenu_SetSelectedValue(dd, currentKey)
    return dd
end

-- ============================================================
--  BUILD PANEL
-- ============================================================
local function BuildPanel()
    if not (SCB and SCB.Options and SCB.Options.category) then return end

    local panel = CreateFrame("Frame")
    panel.name = "Instant Cast"

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("OCB - Instant Cast")

    local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetText("GCD bar for instant-cast spells")

    local yOf = -60

    -- ---- Toggles ----
    local enableCb = MakeCheck(panel, "Enable instant cast bar", yOf, OCBInstantCastDB.enabled)
    enableCb:SetScript("OnClick", function(self)
        OCBInstantCastDB.enabled = self:GetChecked()
        if SCB and SCB.Profiles then SCB.Profiles:SaveCurrent() end
    end)
    panel.enableCb = enableCb ; yOf = yOf - 30

    local mountCb = MakeCheck(panel, "Disable while mounted", yOf, OCBInstantCastDB.disableWhileMounted)
    mountCb:SetScript("OnClick", function(self)
        OCBInstantCastDB.disableWhileMounted = self:GetChecked()
        if SCB and SCB.Profiles then SCB.Profiles:SaveCurrent() end
    end)
    panel.mountCb = mountCb ; yOf = yOf - 30

    local flightCb = MakeCheck(panel, "Disable while Druid flight form", yOf,
                                OCBInstantCastDB.disableWhileDruidFlightForm)
    flightCb:SetScript("OnClick", function(self)
        OCBInstantCastDB.disableWhileDruidFlightForm = self:GetChecked()
        if SCB and SCB.Profiles then SCB.Profiles:SaveCurrent() end
    end)
    panel.flightCb = flightCb ; yOf = yOf - 40

    -- ---- Spell GCD Overrides ----
    MakeSectionLabel(panel, "-- Spell GCD Overrides --", yOf) ; yOf = yOf - 22

    local hint = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", 20, yOf)
    hint:SetText("Override the GCD used for a specific spell. Use 0s to suppress the bar entirely.")
    yOf = yOf - 22

    local idLbl = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    idLbl:SetPoint("TOPLEFT", 20, yOf) ; idLbl:SetText("Spell ID :") ; yOf = yOf - 20
    local idBox = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    idBox:SetPoint("TOPLEFT", 20, yOf) ; idBox:SetSize(120, 20)
    idBox:SetAutoFocus(false) ; idBox:SetNumeric(true) ; idBox:SetMaxLetters(8)

    local idFoundLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    idFoundLbl:SetPoint("LEFT", idBox, "RIGHT", 8, 0)
    idFoundLbl:SetText("")
    idBox:SetScript("OnTextChanged", function(self)
        local sid = tonumber(self:GetText())
        if sid and C_Spell and C_Spell.GetSpellInfo then
            local info = C_Spell.GetSpellInfo(sid)
            idFoundLbl:SetText(info and ("|cff00ff00" .. info.name .. "|r") or "|cffff4444Not found|r")
        else
            idFoundLbl:SetText("")
        end
    end)
    yOf = yOf - 28

    local gcdLbl = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    gcdLbl:SetPoint("TOPLEFT", 20, yOf) ; gcdLbl:SetText("GCD :") ; yOf = yOf - 20
    local gcdOpts = {
        {key="0",   label="0s  -  Suppress bar"},
        {key="1.0", label="1.0s  -  1-second GCD"},
        {key="1.5", label="1.5s  -  1.5s GCD (standard)"},
    }
    local gcdKey = "1.5"
    local gcdDrop = MakeDropdown(panel, gcdOpts, gcdKey, 20, yOf, 220, function(k) gcdKey = k end)
    panel.gcdDrop = gcdDrop ; yOf = yOf - 32

    local addBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    addBtn:SetSize(120, 24) ; addBtn:SetPoint("TOPLEFT", 20, yOf)
    addBtn:SetText("Add / Update") ; yOf = yOf - 32

    MakeSectionLabel(panel, "-- Current Overrides --", yOf) ; yOf = yOf - 22

    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 14, yOf)
    scrollFrame:SetSize(430, 180)
    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(400, 1) ; scrollFrame:SetScrollChild(scrollChild)

    local rowFrames = {}
    local function RefreshICList()
        for _, row in ipairs(rowFrames) do row:Hide() end
        rowFrames = {}
        local ry = 0
        for spellID, data in pairs(OCBInstantCastDB.overrides or {}) do
            local row = CreateFrame("Frame", nil, scrollChild)
            row:SetSize(380, 22) ; row:SetPoint("TOPLEFT", 0, -ry)
            local txt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            txt:SetPoint("LEFT", 4, 0)
            local spellName = ""
            if C_Spell and C_Spell.GetSpellInfo then
                local info = C_Spell.GetSpellInfo(tonumber(spellID))
                if info then spellName = " - "..info.name end
            end
            local baseStr = (data.base == 0) and "Suppress" or (tostring(data.base).."s")
            txt:SetText(string.format("ID %d%s  ->  %s", tonumber(spellID), spellName, baseStr))
            local remBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            remBtn:SetSize(70, 18) ; remBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            remBtn:SetText("Remove")
            local sid = spellID
            remBtn:SetScript("OnClick", function()
                OCBInstantCastDB.overrides[sid] = nil
                if SCB and SCB.Profiles then SCB.Profiles:SaveCurrent() end
                RefreshICList()
            end)
            rowFrames[#rowFrames+1] = row
            ry = ry + 24
        end
        scrollChild:SetHeight(math.max(ry, 22))
    end

    addBtn:SetScript("OnClick", function()
        local sid = tonumber(idBox:GetText())
        if not sid then return end
        OCBInstantCastDB.overrides[sid] = { base = tonumber(gcdKey) }
        if SCB and SCB.Profiles then SCB.Profiles:SaveCurrent() end
        idBox:SetText("") ; idFoundLbl:SetText("") ; RefreshICList()
    end)

    panel:SetScript("OnShow", function() RefreshICList() end)
    RefreshICList()

    -- Reset button (bottom of panel)
    local rstBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    rstBtn:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 14, 4)
    rstBtn:SetSize(190, 24) ; rstBtn:SetText("Reset Instant Cast Defaults")
    rstBtn:SetScript("OnClick", function()
        if OCBInstantCast and OCBInstantCast.Reset then
            OCBInstantCast.Reset()
            panel.enableCb:SetChecked(OCBInstantCastDB.enabled)
            panel.mountCb:SetChecked(OCBInstantCastDB.disableWhileMounted)
            panel.flightCb:SetChecked(OCBInstantCastDB.disableWhileDruidFlightForm)
            RefreshICList()
        end
    end)

    -- ---- Register as sub-panel under the main OCB category ----
    if Settings and Settings.RegisterCanvasLayoutSubcategory then
        local subcat = Settings.RegisterCanvasLayoutSubcategory(
            SCB.Options.category, panel, panel.name)
        Settings.RegisterAddOnCategory(subcat)
        SCB.Options.instantCastCategory = subcat
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end

-- ============================================================
--  INIT  — defer until PLAYER_LOGIN so SCB.Options.category exists
-- ============================================================
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        BuildPanel()
    end
end)
