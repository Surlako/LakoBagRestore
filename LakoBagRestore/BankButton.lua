local _, ns = ...
local BankButton = {}
ns.BankButton = BankButton
local attached = setmetatable({}, {__mode = "k"})
local listening

function BankButton.SyncIgnoredSlots(layout)
    local bgr, config = Baganator, BAGANATOR_CONFIG
    local characterAPI = Syndicator and Syndicator.API and Syndicator.API.GetCurrentCharacter
    if not (layout and bgr and bgr.CallbackRegistry and bgr.CallbackRegistry.TriggerEvent
        and characterAPI and type(config) == "table" and type(config.Profiles) == "table"
        and type(config.CharacterSpecific) == "table") then return false end
    local profile = config.Profiles[BAGANATOR_CURRENT_PROFILE]
    local counts = config.CharacterSpecific.sort_ignore_slots_count_2
    if type(profile) ~= "table" or type(profile.sort_ignore_slots_at_end) ~= "boolean"
        or type(counts) ~= "table" then return false end
    local character = characterAPI()
    if not character then return false end
    local capacity = 0
    for bag = 0, 4 do capacity = capacity + (C_Container.GetContainerNumSlots(bag) or 0) end
    if capacity == 0 then return false end
    local count = math.max(0, math.floor(tonumber(layout.saveSlotCount) or 0))
    count = count == 0 and capacity or math.min(count, capacity)
    local fromBottom = layout.saveFromBottom and true or false
    local changed = {}
    -- These are the same storage locations and events used by Baganator's
    -- Config.Set: direction belongs to the active profile; count to this character.
    -- There is no public setting setter in the supported Baganator build.
    if profile.sort_ignore_slots_at_end ~= fromBottom then
        profile.sort_ignore_slots_at_end = fromBottom
        changed[#changed + 1] = "sort_ignore_slots_at_end"
    end
    if counts[character] ~= count then
        counts[character] = count
        changed[#changed + 1] = "sort_ignore_slots_count_2"
    end
    -- Write both values before notifying listeners, so the open options window
    -- sees a consistent pair. Do not run a sort or write the ignored-bank count.
    for _, setting in ipairs(changed) do bgr.CallbackRegistry:TriggerEvent("SettingChanged", setting) end
    return true
end

function BankButton.Initialize(toggle)
    local bgr = Baganator
    local skins = bgr and bgr.API and bgr.API.Skins
    if listening or not (skins and skins.GetAllFrames and skins.RegisterListener and bgr.Skins) then return end
    listening = true
    local function attach(details)
        if details.regionType ~= "ButtonFrame" then return end
        local isBagOrBank = false
        for _, tag in ipairs(details.tags or {}) do
            if tag == "bank" or tag == "backpack" then isBagOrBank = true end
        end
        local host = details.region
        if not isBagOrBank or attached[host] or not (host.ButtonsManager and host.ButtonsManager.Arrange) then return end
        local manager = host.ButtonsManager
        local button = CreateFrame("Button", nil, host, "BaganatorTooltipIconButtonTemplate")
        attached[host] = button
        button.tooltipHeader = "LakoBagRestore"
        button.tooltipText = "Open saved bag layouts. Save, bank and restore your items."
        button.Icon = button:CreateTexture(nil, "ARTWORK")
        button.Icon:SetAtlas("common-icon-rotateleft")
        button.Icon:SetSize(14, 14)
        button.Icon:SetPoint("CENTER", 0, -1)
        button:SetScript("OnClick", toggle)
        -- Use Baganator's own icon-button skin, including its EUI/Dark skins.
        bgr.Skins.AddFrame("IconButton", button, {"lakobagrestore"})

        local function arrange()
            local left = manager.active and manager.active.topLeft
            if not left then button:Hide(); return end
            -- Repeated layout/OnShow calls must not append the same button twice.
            for index = #left, 1, -1 do if left[index] == button then table.remove(left, index) end end
            local anchor = left[#left]
            button:ClearAllPoints()
            if anchor then
                button:SetSize(anchor:GetWidth(), anchor:GetHeight())
                button:SetPoint("LEFT", anchor, "RIGHT", 0, 0)
            else
                button:SetSize(28, 22)
                button:SetPoint("TOPLEFT", host, "TOPLEFT", 2, -1)
            end
            button:SetFrameLevel(anchor and anchor:GetFrameLevel() or host:GetFrameLevel() + 10)
            button:Show()
            table.insert(left, button)
        end
        hooksecurefunc(manager, "Arrange", arrange)
        host:HookScript("OnShow", arrange)
        arrange()
    end
    -- Handle each bag/bank view separately so both get the same native button,
    -- including newly-created views after a layout or skin switch.
    skins.RegisterListener(attach)
    local frames = skins.GetAllFrames()
    -- AddFrame adds our button to this list; iterate only the original frames.
    local count = #frames
    for index = 1, count do attach(frames[index]) end
end
