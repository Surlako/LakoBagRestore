local addonName, ns = ...
local Style = {}
ns.Style = Style
local skin, registered
local widgets = {}
local backdrop = {bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1, insets = {left = 1, right = 1, top = 1, bottom = 1}}

local function apply(kind, frame)
    if not skin then return end
    if kind == "Shell" then skin.Shell(frame, {bottomBar = 64})
    elseif kind == "Button" then
        skin.Button(frame)
        if skin.StateButtonLabel then skin.StateButtonLabel(frame) end
    elseif kind == "SquareIcon" then skin.SquareIcon(frame)
    elseif skin[kind] then skin[kind](frame) end
end
local function remember(kind, frame)
    widgets[#widgets + 1] = {kind, frame}
    apply(kind, frame)
end
function Style.Initialize()
    if registered or not (EllesmereUI and EllesmereUI.RegisterSkin) then return end
    registered = true
    EllesmereUI.RegisterSkin(addonName, function(handle)
        skin = handle
        for _, widget in ipairs(widgets) do apply(widget[1], widget[2]) end
    end)
end
function Style.Panel(frame, shell)
    frame:SetBackdrop(backdrop)
    frame:SetBackdropColor(0.055, 0.06, 0.07, 0.98)
    frame:SetBackdropBorderColor(1, 1, 1, 0.14)
    remember(shell and "Shell" or "Panel", frame)
end
function Style.Dialog(frame)
    -- Keep confirmation text opaque even if the user's EUI panel fill is translucent.
    -- Fonts and controls still use EUI; this small modal owns its solid backing.
    frame:SetBackdrop(backdrop)
    frame:SetBackdropColor(0.06, 0.065, 0.075, 1)
    frame:SetBackdropBorderColor(0.3, 0.32, 0.35, 1)
    local header = frame:CreateTexture(nil, "BACKGROUND")
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(33)
    header:SetColorTexture(0.03, 0.033, 0.04, 1)
end
function Style.Font(parent, template, text, muted)
    local label = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    label:SetTextColor(muted and 0.78 or 0.94, muted and 0.81 or 0.96, muted and 0.85 or 0.98)
    label:SetJustifyH("LEFT")
    if text then label:SetText(text) end
    remember("Font", label)
    return label
end
function Style.Button(parent, text, width, height, click)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width, height)
    b:SetBackdrop(backdrop)
    b:SetBackdropColor(0.1, 0.11, 0.13, 1)
    b:SetBackdropBorderColor(1, 1, 1, 0.16)
    local label = Style.Font(b, "GameFontHighlightSmall", text)
    label:SetPoint("CENTER")
    b:SetFontString(label)
    b:SetScript("OnClick", click)
    b:HookScript("OnEnter", function(self)
        if not skin and self:IsEnabled() then self:SetBackdropColor(0.18, 0.2, 0.23, 1) end
    end)
    b:HookScript("OnLeave", function(self)
        if not skin then self:SetBackdropColor(0.1, 0.11, 0.13, 1) end
    end)
    b:HookScript("OnEnable", function() label:SetTextColor(0.9, 0.92, 0.94) end)
    b:HookScript("OnDisable", function() label:SetTextColor(0.38, 0.4, 0.43) end)
    remember("Button", b)
    return b
end
function Style.Checkbox(parent)
    local b = CreateFrame("CheckButton", nil, parent, "BackdropTemplate")
    b:SetSize(18, 18)
    b:SetBackdrop(backdrop)
    b:SetBackdropColor(0.035, 0.04, 0.05, 1)
    b:SetBackdropBorderColor(1, 1, 1, 0.22)
    local check = b:CreateTexture(nil, "ARTWORK")
    check:SetColorTexture(0.35, 0.75, 0.83, 1)
    check:SetSize(10, 10)
    check:SetPoint("CENTER")
    b:SetCheckedTexture(check)
    remember("Checkbox", b)
    return b
end
function Style.Input(parent, width, height)
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetSize(width, height)
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetTextInsets(8, 8, 0, 0)
    box:SetBackdrop(backdrop)
    box:SetBackdropColor(0.035, 0.04, 0.05, 1)
    box:SetBackdropBorderColor(1, 1, 1, 0.22)
    remember("EditBox", box)
    return box
end
function Style.Icon(icon)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    remember("SquareIcon", icon)
end
function Style.Close(button) remember("CloseButton", button) end
function Style.Scroll(scrollbar) if scrollbar then remember("ScrollBar", scrollbar) end end
