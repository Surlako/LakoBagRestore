local _, ns = ...
local BankButton = {}
ns.BankButton = BankButton
local attached = setmetatable({}, {__mode = "k"})
local listening

function BankButton.Initialize(toggle)
    local bgr = Baganator
    local skins = bgr and bgr.API and bgr.API.Skins
    if listening or not (skins and skins.GetAllFrames and skins.RegisterListener and bgr.Skins) then return end
    listening = true
    local function attach(details)
        if details.regionType ~= "ButtonFrame" then return end
        local isBank = false
        for _, tag in ipairs(details.tags or {}) do if tag == "bank" then isBank = true end end
        local host = details.region
        if not isBank or attached[host] or not (host.ButtonsManager and host.ButtonsManager.Arrange) then return end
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
    -- The public RegisterRegion API only supports backpacks. Listen for bank
    -- frames instead, and attach after each bank's native button arrangement.
    skins.RegisterListener(attach)
    local frames = skins.GetAllFrames()
    -- AddFrame adds our button to this list; iterate only the original frames.
    local count = #frames
    for index = 1, count do attach(frames[index]) end
end
