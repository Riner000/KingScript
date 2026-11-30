-- ============================================================
-- Krypton Hub · Rivals Edition  v2.2
-- Executor: Roblox Luau (Synapse X / Script-Ware / Fluxus)
-- Orb: KC logo pill + live FPS, click to toggle menu
-- Pro Aim Engine: reaction delay, ease, overshoot, jitter
-- ============================================================

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local Camera            = workspace.CurrentCamera
local lp                = Players.LocalPlayer
local lpgui             = lp:WaitForChild("PlayerGui")

-- ── Config ───────────────────────────────────────────────────
local CFG = {
    AimbotEnabled       = false,
    AimbotFOV           = 71,
    AimbotRange         = 300,
    AimbotCondition     = "OnShoot",
    AimbotMode          = "NearestCrosshair",
    AimbotHitPart       = "Head",
    AimbotSmooth        = true,
    AimbotSmoothFactor  = 0.25,
    ShowFOVCircle       = true,

    -- Pro Aim
    AimbotReactionMs    = 80,
    AimbotOvershoot     = 0.18,
    AimbotJitter        = 1.2,
    AimbotEaseIn        = 0.12,
    AimbotEaseOut       = 0.55,

    VisualEnabled = true,
    LineESP       = true,
    BoxESP        = false,
    NameESP       = true,
    HealthESP     = true,
    SkeletonESP   = true,
    HighlightESP  = false,
    ESPRange      = 500,

    ColEnemy    = Color3.fromRGB(255, 68, 68),
    ColTeam     = Color3.fromRGB(34, 197, 94),
    ColSkeleton = Color3.fromRGB(168, 85, 247),
    ColHealth   = Color3.fromRGB(34, 197, 94),

    FPSBoost        = false,
    GraphicsQuality = 1,
    FPSCap          = 144,
    SpeedHack       = false,
    SpeedFactor     = 1.0,
    InfJump         = false,
    NoClip          = false,
}

-- ── STUB: Rivals rig bones ───────────────────────────────────
local BONES = {
    {"Head","UpperTorso"},{"UpperTorso","LowerTorso"},
    {"LowerTorso","LeftUpperLeg"},{"LeftUpperLeg","LeftLowerLeg"},{"LeftLowerLeg","LeftFoot"},
    {"LowerTorso","RightUpperLeg"},{"RightUpperLeg","RightLowerLeg"},{"RightLowerLeg","RightFoot"},
    {"UpperTorso","LeftUpperArm"},{"LeftUpperArm","LeftLowerArm"},{"LeftLowerArm","LeftHand"},
    {"UpperTorso","RightUpperArm"},{"RightUpperArm","RightLowerArm"},{"RightLowerArm","RightHand"},
}

-- ── Utilities ────────────────────────────────────────────────
local function W2S(pos)
    local v, inView = Camera:WorldToViewportPoint(pos)
    return Vector2.new(v.X, v.Y), v.Z > 0, v.Z
end
local function GetRoot(char) return char and char:FindFirstChild("HumanoidRootPart") end
local function GetHum(char)  return char and char:FindFirstChildOfClass("Humanoid") end
local function Alive(p)
    local c = p.Character
    local h = GetHum(c)
    return c and h and h.Health > 0
end
local function ScreenCenter()
    local v = Camera.ViewportSize
    return Vector2.new(v.X / 2, v.Y / 2)
end

-- ── FPS counter ──────────────────────────────────────────────
local fpsValue = 60
local fpsCount, fpsTimer = 0, 0
RunService.RenderStepped:Connect(function(dt)
    fpsCount += 1
    fpsTimer += dt
    if fpsTimer >= 0.5 then
        fpsValue = math.round(fpsCount / fpsTimer)
        fpsCount, fpsTimer = 0, 0
    end
end)

-- ── FOV circle ───────────────────────────────────────────────
local fovCircle       = Drawing.new("Circle")
fovCircle.Visible     = false
fovCircle.Thickness   = 1
fovCircle.Color       = Color3.fromRGB(255, 255, 255)
fovCircle.Filled      = false
fovCircle.NumSides    = 64

-- ── ESP pool ─────────────────────────────────────────────────
local pool = {}

local function NewDraw(kind, t)
    local d = Drawing.new(kind)
    for k, v in pairs(t) do d[k] = v end
    return d
end

local function EnsureESP(player)
    if pool[player] then return pool[player] end
    local t = {}
    t.line = NewDraw("Line", {Visible=false, Thickness=1, Color=CFG.ColEnemy})
    t.box  = {}
    for i = 1, 4 do
        t.box[i] = NewDraw("Line", {Visible=false, Thickness=1, Color=CFG.ColEnemy})
    end
    t.name  = NewDraw("Text", {Visible=false, Size=12, Color=Color3.new(1,1,1),
                Outline=true, OutlineColor=Color3.new(0,0,0)})
    t.dist  = NewDraw("Text", {Visible=false, Size=11, Color=Color3.fromRGB(220,220,220),
                Outline=true, OutlineColor=Color3.new(0,0,0)})
    t.hpBg  = NewDraw("Line", {Visible=false, Thickness=4, Color=Color3.fromRGB(40,40,40)})
    t.hpFg  = NewDraw("Line", {Visible=false, Thickness=4, Color=CFG.ColHealth})
    t.bones = {}
    for i = 1, #BONES do
        t.bones[i] = NewDraw("Line", {Visible=false, Thickness=1, Color=CFG.ColSkeleton})
    end
    t.highlight = nil
    pool[player] = t
    return t
end

local function HideESP(t)
    if not t then return end
    t.line.Visible = false
    t.name.Visible = false
    t.dist.Visible = false
    t.hpBg.Visible = false
    t.hpFg.Visible = false
    for _, l in ipairs(t.box)   do l.Visible = false end
    for _, b in ipairs(t.bones) do b.Visible = false end
end

local function CleanESP(player)
    local t = pool[player]
    if not t then return end
    t.line:Remove(); t.name:Remove(); t.dist:Remove()
    t.hpBg:Remove(); t.hpFg:Remove()
    for _, l in ipairs(t.box)   do l:Remove() end
    for _, b in ipairs(t.bones) do b:Remove() end
    if t.highlight then t.highlight:Destroy() end
    pool[player] = nil
end

-- ── Target selection ─────────────────────────────────────────
local function SelectTarget()
    local best, bestScore = nil, math.huge
    for _, p in ipairs(Players:GetPlayers()) do
        if p == lp or not Alive(p) then continue end
        local root = GetRoot(p.Character)
        if not root then continue end
        local dist = (root.Position - Camera.CFrame.Position).Magnitude
        if dist > CFG.AimbotRange then continue end
        local sp, inView = W2S(root.Position)
        if not inView then continue end
        local fovDist = (sp - ScreenCenter()).Magnitude
        if fovDist > CFG.AimbotFOV then continue end
        local hum = GetHum(p.Character)
        local score =
            CFG.AimbotMode == "NearestCrosshair" and fovDist or
            CFG.AimbotMode == "Weakest"          and (hum and hum.Health or math.huge) or
            CFG.AimbotMode == "Farthest"         and -dist or
            dist
        if score < bestScore then bestScore = score; best = p end
    end
    return best
end

local function ShouldAim()
    if CFG.AimbotCondition == "Always" or CFG.AimbotCondition == "Auto" then return true end
    if CFG.AimbotCondition == "RightHold" then
        return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
    end
    return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
end

-- ── Pro Aim Engine ────────────────────────────────────────────
local aimState = {
    target         = nil,
    reactionEnd    = 0,
    phase          = "idle",
    overshootDone  = false,
    velocity       = Vector2.zero,
}
local aimTotalDist = 0
local RNG = Random.new()

local function RandJitter(mag)
    return Vector2.new(
        (RNG:NextNumber() * 2 - 1) * mag,
        (RNG:NextNumber() * 2 - 1) * mag * 0.6
    )
end

local function EasedAlpha(distPx, totalPx)
    local t = 1 - math.clamp(distPx / math.max(totalPx, 1), 0, 1)
    return t * t * (3 - 2 * t)
end

local function ProAimStep()
    if not CFG.AimbotEnabled or not ShouldAim() then
        aimState.phase  = "idle"
        aimState.target = nil
        return
    end

    local tgt = SelectTarget()

    if tgt ~= aimState.target then
        aimState.target        = tgt
        aimState.phase         = tgt and "reacting" or "idle"
        aimState.reactionEnd   = tick() + CFG.AimbotReactionMs / 1000
        aimState.overshootDone = false
        aimState.velocity      = Vector2.zero
        if tgt then
            local part = tgt.Character:FindFirstChild(CFG.AimbotHitPart)
                      or tgt.Character:FindFirstChild("Head")
            if part then
                local sp, inV = W2S(part.Position)
                if inV then aimTotalDist = (sp - ScreenCenter()).Magnitude end
            end
        end
        return
    end

    if not tgt or aimState.phase == "idle" then return end

    if aimState.phase == "reacting" then
        if tick() < aimState.reactionEnd then return end
        aimState.phase = "moving"
    end

    local char = tgt.Character
    if not char then aimState.phase = "idle"; return end

    local part = char:FindFirstChild(CFG.AimbotHitPart)
              or char:FindFirstChild("Head")
    if not part then return end

    local sp, inView = W2S(part.Position)
    if not inView then aimState.phase = "idle"; return end

    local center = ScreenCenter()
    local delta  = sp - center
    local distPx = delta.Magnitude

    if distPx < 1.5 then
        aimState.phase = "idle"
        return
    end

    local eased     = EasedAlpha(distPx, aimTotalDist)
    local lerpSpeed = CFG.AimbotEaseIn + (CFG.AimbotEaseOut - CFG.AimbotEaseIn) * eased

    local overshootBias = Vector2.zero
    if not aimState.overshootDone and eased > 0.65 then
        aimState.overshootDone = true
        overshootBias = delta.Unit * (distPx * CFG.AimbotOvershoot)
    end

    local jitterMag = CFG.AimbotJitter * (1 - eased)
    local jitter    = RandJitter(jitterMag)

    local move = (delta + overshootBias) * lerpSpeed + jitter
    if move.Magnitude > 40 then move = move.Unit * 40 end

    aimState.velocity = aimState.velocity * 0.3 + move * 0.7

    -- STUB: uncomment đúng executor
    -- mousemoverel(aimState.velocity.X, aimState.velocity.Y)   -- Synapse X / Fluxus
    -- mouse1move(aimState.velocity.X, aimState.velocity.Y)     -- Script-Ware
end

-- ── Box ESP ──────────────────────────────────────────────────
local function DrawBox(t, char, spRoot)
    local head = char:FindFirstChild("Head")
    if not head then for _, l in ipairs(t.box) do l.Visible = false end return end
    local spH, inH = W2S(head.Position)
    if not inH then for _, l in ipairs(t.box) do l.Visible = false end return end
    local h  = math.abs(spRoot.Y - spH.Y)
    local w  = h * 0.5
    local cx = spRoot.X
    local top = math.min(spH.Y, spRoot.Y)
    local bot = top + h
    local tl = Vector2.new(cx-w/2, top); local tr = Vector2.new(cx+w/2, top)
    local bl = Vector2.new(cx-w/2, bot); local br = Vector2.new(cx+w/2, bot)
    local sides = {{tl,tr},{tr,br},{br,bl},{bl,tl}}
    for i, s in ipairs(sides) do
        t.box[i].From = s[1]; t.box[i].To = s[2]; t.box[i].Visible = CFG.BoxESP
    end
end

-- ── Skeleton ─────────────────────────────────────────────────
local function DrawSkeleton(t, char)
    for i, bone in ipairs(BONES) do
        local pA = char:FindFirstChild(bone[1])
        local pB = char:FindFirstChild(bone[2])
        if pA and pB then
            local spA, inA = W2S(pA.Position)
            local spB, inB = W2S(pB.Position)
            if inA and inB then
                t.bones[i].From = spA; t.bones[i].To = spB; t.bones[i].Visible = true
            else t.bones[i].Visible = false end
        else t.bones[i].Visible = false end
    end
end

-- ── Misc ─────────────────────────────────────────────────────
local settingsService = game:GetService("UserGameSettings")
local function ApplyGraphics()
    if CFG.FPSBoost then
        settingsService.SavedQualityLevel = Enum.SavedQualitySetting.QualityLevel1
    else
        local lvl = Enum.SavedQualitySetting["QualityLevel" .. CFG.GraphicsQuality]
        if lvl then settingsService.SavedQualityLevel = lvl end
    end
end

local _origWalkSpeed, _origJumpPower = 16, 50
local noClipConn

local function ApplySpeed()
    local char = lp.Character
    local hum  = char and GetHum(char)
    if not hum then return end
    hum.WalkSpeed = CFG.SpeedHack and (_origWalkSpeed * CFG.SpeedFactor) or _origWalkSpeed
    hum.JumpPower = CFG.InfJump and 999 or _origJumpPower
end

local function ApplyNoClip()
    if noClipConn then noClipConn:Disconnect(); noClipConn = nil end
    if not CFG.NoClip then
        local char = lp.Character
        if char then
            for _, p in ipairs(char:GetDescendants()) do
                if p:IsA("BasePart") then p.CanCollide = true end
            end
        end
        return
    end
    noClipConn = RunService.Stepped:Connect(function()
        local char = lp.Character; if not char then return end
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") then p.CanCollide = false end
        end
    end)
end

-- ── ScreenGui (safe parent) ───────────────────────────────────
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name              = "KryptonHub"
ScreenGui.ResetOnSpawn      = false
ScreenGui.ZIndexBehavior    = Enum.ZIndexBehavior.Sibling
ScreenGui.IgnoreGuiInset    = true

local function SafeParent(gui)
    if gethui then
        gui.Parent = gethui()
    elseif syn and syn.protect_gui then
        syn.protect_gui(gui)
        gui.Parent = game:GetService("CoreGui")
    elseif pcall(function() gui.Parent = game:GetService("CoreGui") end) then
        -- ok
    else
        gui.Parent = lpgui
    end
end
SafeParent(ScreenGui)

-- ── Orb (pill: KC logo + FPS) ────────────────────────────────
local OrbFrame = Instance.new("Frame")
OrbFrame.Size                   = UDim2.new(0, 130, 0, 42)
OrbFrame.Position               = UDim2.new(0, 12, 0, 12)
OrbFrame.BackgroundColor3       = Color3.fromRGB(10, 10, 16)
OrbFrame.BackgroundTransparency = 0.08
OrbFrame.BorderSizePixel        = 0
OrbFrame.Parent                 = ScreenGui
Instance.new("UICorner", OrbFrame).CornerRadius = UDim.new(1, 0)

local OrbStroke = Instance.new("UIStroke")
OrbStroke.Color        = Color3.fromRGB(0, 140, 255)
OrbStroke.Thickness    = 1.2
OrbStroke.Transparency = 0.4
OrbStroke.Parent       = OrbFrame

-- Logo circle
local LogoCircle = Instance.new("Frame")
LogoCircle.Size             = UDim2.new(0, 42, 0, 42)
LogoCircle.Position         = UDim2.new(0, 0, 0, 0)
LogoCircle.BackgroundColor3 = Color3.fromRGB(0, 100, 220)
LogoCircle.BorderSizePixel  = 0
LogoCircle.ClipsDescendants = true
LogoCircle.Parent           = OrbFrame
Instance.new("UICorner", LogoCircle).CornerRadius = UDim.new(1, 0)

local cg = Instance.new("UIGradient")
cg.Color    = ColorSequence.new{
    ColorSequenceKeypoint.new(0, Color3.fromRGB(0, 160, 255)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(0,  70, 180)),
}
cg.Rotation = 135
cg.Parent   = LogoCircle

-- Chữ K
local KLbl = Instance.new("TextLabel")
KLbl.Size                   = UDim2.new(0, 24, 1, -4)
KLbl.Position               = UDim2.new(0, 2, 0, 2)
KLbl.BackgroundTransparency = 1
KLbl.Text                   = "K"
KLbl.Font                   = Enum.Font.GothamBold
KLbl.TextSize               = 22
KLbl.TextColor3             = Color3.fromRGB(0, 220, 255)
KLbl.TextXAlignment         = Enum.TextXAlignment.Center
KLbl.TextYAlignment         = Enum.TextYAlignment.Center
KLbl.TextStrokeColor3       = Color3.fromRGB(0, 60, 140)
KLbl.TextStrokeTransparency = 0.3
KLbl.Parent                 = LogoCircle

-- Chữ C
local CLbl = Instance.new("TextLabel")
CLbl.Size                   = UDim2.new(0, 20, 1, -8)
CLbl.Position               = UDim2.new(0, 20, 0, 4)
CLbl.BackgroundTransparency = 1
CLbl.Text                   = "C"
CLbl.Font                   = Enum.Font.GothamBold
CLbl.TextSize               = 18
CLbl.TextColor3             = Color3.fromRGB(20, 20, 30)
CLbl.TextXAlignment         = Enum.TextXAlignment.Center
CLbl.TextYAlignment         = Enum.TextYAlignment.Center
CLbl.TextStrokeColor3       = Color3.fromRGB(0, 0, 0)
CLbl.TextStrokeTransparency = 0.5
CLbl.Parent                 = LogoCircle

-- Crown
local Crown = Instance.new("TextLabel")
Crown.Size                   = UDim2.new(0, 14, 0, 10)
Crown.Position               = UDim2.new(0, 24, 0, 2)
Crown.BackgroundTransparency = 1
Crown.Text                   = "♛"
Crown.Font                   = Enum.Font.GothamBold
Crown.TextSize               = 9
Crown.TextColor3             = Color3.fromRGB(0, 180, 255)
Crown.TextXAlignment         = Enum.TextXAlignment.Center
Crown.TextYAlignment         = Enum.TextYAlignment.Center
Crown.Parent                 = LogoCircle

-- FPS label
local FpsLabel = Instance.new("TextLabel")
FpsLabel.Size               = UDim2.new(1, -50, 1, 0)
FpsLabel.Position           = UDim2.new(0, 48, 0, 0)
FpsLabel.BackgroundTransparency = 1
FpsLabel.Text               = "60.0fps"
FpsLabel.Font               = Enum.Font.GothamBold
FpsLabel.TextSize           = 14
FpsLabel.TextColor3         = Color3.fromRGB(80, 220, 80)
FpsLabel.TextXAlignment     = Enum.TextXAlignment.Left
FpsLabel.TextYAlignment     = Enum.TextYAlignment.Center
FpsLabel.Parent             = OrbFrame

-- Nút bấm
local OrbBtn = Instance.new("TextButton")
OrbBtn.Size                 = UDim2.new(1, 0, 1, 0)
OrbBtn.BackgroundTransparency = 1
OrbBtn.Text                 = ""
OrbBtn.ZIndex               = 10
OrbBtn.Parent               = OrbFrame

-- ── Menu window ──────────────────────────────────────────────
local MenuFrame = Instance.new("Frame")
MenuFrame.Size            = UDim2.new(0, 360, 0, 480)
MenuFrame.Position        = UDim2.new(0, 12, 0, 62)
MenuFrame.BackgroundColor3 = Color3.fromRGB(243, 243, 243)
MenuFrame.BorderSizePixel = 0
MenuFrame.Visible         = false
MenuFrame.Parent          = ScreenGui
Instance.new("UICorner", MenuFrame).CornerRadius = UDim.new(0, 8)
local MenuStroke = Instance.new("UIStroke")
MenuStroke.Color     = Color3.fromRGB(200, 200, 200)
MenuStroke.Thickness = 0.5
MenuStroke.Parent    = MenuFrame

-- Titlebar
local TitleBar = Instance.new("Frame")
TitleBar.Size             = UDim2.new(1, 0, 0, 30)
TitleBar.BackgroundColor3 = Color3.fromRGB(236, 236, 236)
TitleBar.BorderSizePixel  = 0
TitleBar.Parent           = MenuFrame
local TitleLine = Instance.new("Frame")
TitleLine.Size            = UDim2.new(1, 0, 0, 1)
TitleLine.Position        = UDim2.new(0, 0, 1, -1)
TitleLine.BackgroundColor3 = Color3.fromRGB(210, 210, 210)
TitleLine.BorderSizePixel = 0
TitleLine.Parent          = TitleBar

local TitleText = Instance.new("TextLabel")
TitleText.Size               = UDim2.new(1, -100, 1, 0)
TitleText.Position           = UDim2.new(0, 10, 0, 0)
TitleText.BackgroundTransparency = 1
TitleText.Text               = "Krypton Hub — Rivals"
TitleText.Font               = Enum.Font.Gotham
TitleText.TextSize           = 12
TitleText.TextColor3         = Color3.fromRGB(30, 30, 30)
TitleText.TextXAlignment     = Enum.TextXAlignment.Left
TitleText.Parent             = TitleBar

local function MakeWinBtn(text, posX, hoverCol)
    local b = Instance.new("TextButton")
    b.Size                 = UDim2.new(0, 46, 1, 0)
    b.Position             = UDim2.new(1, posX, 0, 0)
    b.BackgroundTransparency = 1
    b.Text                 = text
    b.Font                 = Enum.Font.Gotham
    b.TextSize             = 12
    b.TextColor3           = Color3.fromRGB(80, 80, 80)
    b.AutoButtonColor      = false
    b.Parent               = TitleBar
    b.MouseEnter:Connect(function() b.BackgroundTransparency = 0; b.BackgroundColor3 = hoverCol end)
    b.MouseLeave:Connect(function() b.BackgroundTransparency = 1 end)
    return b
end
local MinBtn   = MakeWinBtn("─", -138, Color3.fromRGB(210,210,210))
local MaxBtn   = MakeWinBtn("□", -92,  Color3.fromRGB(210,210,210))
local CloseBtn = MakeWinBtn("✕", -46,  Color3.fromRGB(196,43,28))
CloseBtn.MouseEnter:Connect(function() CloseBtn.TextColor3 = Color3.new(1,1,1) end)
CloseBtn.MouseLeave:Connect(function() CloseBtn.TextColor3 = Color3.fromRGB(80,80,80) end)

-- Sidebar
local Sidebar = Instance.new("Frame")
Sidebar.Size             = UDim2.new(0, 110, 1, -30)
Sidebar.Position         = UDim2.new(0, 0, 0, 30)
Sidebar.BackgroundColor3 = Color3.fromRGB(235, 235, 235)
Sidebar.BorderSizePixel  = 0
Sidebar.Parent           = MenuFrame
local SideLine = Instance.new("Frame")
SideLine.Size            = UDim2.new(0, 1, 1, 0)
SideLine.Position        = UDim2.new(1, -1, 0, 0)
SideLine.BackgroundColor3 = Color3.fromRGB(210,210,210)
SideLine.BorderSizePixel = 0
SideLine.Parent          = Sidebar
local SideLayout = Instance.new("UIListLayout")
SideLayout.SortOrder = Enum.SortOrder.LayoutOrder
SideLayout.Padding   = UDim.new(0, 2)
SideLayout.Parent    = Sidebar
local SidePad = Instance.new("UIPadding")
SidePad.PaddingTop   = UDim.new(0, 5)
SidePad.PaddingLeft  = UDim.new(0, 3)
SidePad.PaddingRight = UDim.new(0, 3)
SidePad.Parent       = Sidebar

-- Content
local ContentFrame = Instance.new("ScrollingFrame")
ContentFrame.Size                = UDim2.new(1, -110, 1, -52)
ContentFrame.Position            = UDim2.new(0, 110, 0, 30)
ContentFrame.BackgroundColor3    = Color3.fromRGB(243, 243, 243)
ContentFrame.BorderSizePixel     = 0
ContentFrame.ScrollBarThickness  = 3
ContentFrame.ScrollBarImageColor3 = Color3.fromRGB(180,180,180)
ContentFrame.CanvasSize          = UDim2.new(0, 0, 0, 0)
ContentFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
ContentFrame.Parent              = MenuFrame
local ContentLayout = Instance.new("UIListLayout")
ContentLayout.SortOrder = Enum.SortOrder.LayoutOrder
ContentLayout.Padding   = UDim.new(0, 3)
ContentLayout.Parent    = ContentFrame
local ContentPad = Instance.new("UIPadding")
ContentPad.PaddingLeft   = UDim.new(0, 8)
ContentPad.PaddingRight  = UDim.new(0, 8)
ContentPad.PaddingTop    = UDim.new(0, 6)
ContentPad.Parent        = ContentFrame

-- Status bar
local StatusBar = Instance.new("Frame")
StatusBar.Size             = UDim2.new(1, 0, 0, 22)
StatusBar.Position         = UDim2.new(0, 0, 1, -22)
StatusBar.BackgroundColor3 = Color3.fromRGB(230, 230, 230)
StatusBar.BorderSizePixel  = 0
StatusBar.Parent           = MenuFrame
local StatusTopLine = Instance.new("Frame")
StatusTopLine.Size            = UDim2.new(1,0,0,1)
StatusTopLine.BackgroundColor3 = Color3.fromRGB(210,210,210)
StatusTopLine.BorderSizePixel = 0
StatusTopLine.Parent          = StatusBar
local StatusText = Instance.new("TextLabel")
StatusText.Size               = UDim2.new(1, -10, 1, 0)
StatusText.Position           = UDim2.new(0, 8, 0, 0)
StatusText.BackgroundTransparency = 1
StatusText.Text               = "FPS: 60  |  Rivals  |  ✓ Injected"
StatusText.Font               = Enum.Font.Gotham
StatusText.TextSize           = 10
StatusText.TextColor3         = Color3.fromRGB(100,100,100)
StatusText.TextXAlignment     = Enum.TextXAlignment.Left
StatusText.Parent             = StatusBar

-- ── Tab system ───────────────────────────────────────────────
local tabs      = {}
local activeTab = nil

local function MakeSideBtn(icon, label, order)
    local btn = Instance.new("TextButton")
    btn.Size             = UDim2.new(1, 0, 0, 52)
    btn.BackgroundColor3 = Color3.fromRGB(235, 235, 235)
    btn.BorderSizePixel  = 0
    btn.Text             = ""
    btn.LayoutOrder      = order
    btn.AutoButtonColor  = false
    btn.Parent           = Sidebar
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)
    local ic = Instance.new("TextLabel")
    ic.Size               = UDim2.new(1, 0, 0, 22)
    ic.Position           = UDim2.new(0, 0, 0, 6)
    ic.BackgroundTransparency = 1
    ic.Text               = icon
    ic.Font               = Enum.Font.GothamBold
    ic.TextSize           = 16
    ic.TextColor3         = Color3.fromRGB(80, 80, 80)
    ic.Parent             = btn
    local lbl = Instance.new("TextLabel")
    lbl.Size              = UDim2.new(1, 0, 0, 14)
    lbl.Position          = UDim2.new(0, 0, 0, 30)
    lbl.BackgroundTransparency = 1
    lbl.Text              = label
    lbl.Font              = Enum.Font.Gotham
    lbl.TextSize          = 10
    lbl.TextColor3        = Color3.fromRGB(80, 80, 80)
    lbl.Parent            = btn
    return btn
end

local function MakeTabFrame()
    local f = Instance.new("Frame")
    f.Size             = UDim2.new(1, 0, 0, 0)
    f.AutomaticSize    = Enum.AutomaticSize.Y
    f.BackgroundTransparency = 1
    f.Visible          = false
    f.Parent           = ContentFrame
    local lay = Instance.new("UIListLayout")
    lay.SortOrder = Enum.SortOrder.LayoutOrder
    lay.Padding   = UDim.new(0, 3)
    lay.Parent    = f
    return f
end

local function SwitchTab(name)
    for n, t in pairs(tabs) do
        t.frame.Visible = (n == name)
        t.btn.BackgroundColor3 = (n == name)
            and Color3.fromRGB(220, 232, 250)
            or  Color3.fromRGB(235, 235, 235)
        local c = (n == name)
            and Color3.fromRGB(26, 26, 140)
            or  Color3.fromRGB(80, 80, 80)
        for _, ch in ipairs(t.btn:GetChildren()) do
            if ch:IsA("TextLabel") then ch.TextColor3 = c end
        end
    end
    activeTab = name
end

local modDefs = {
    {name="aimbot",   icon="⊕", label="Aimbot",   order=1},
    {name="visual",   icon="◉", label="Visual",   order=2},
    {name="misc",     icon="⚙", label="Misc",     order=4},
    {name="settings", icon="≡", label="Cài đặt",  order=5},
}

local ssep = Instance.new("Frame")
ssep.Size             = UDim2.new(1, -6, 0, 1)
ssep.BackgroundColor3 = Color3.fromRGB(210, 210, 210)
ssep.BorderSizePixel  = 0
ssep.LayoutOrder      = 3
ssep.Parent           = Sidebar

for _, def in ipairs(modDefs) do
    local frame = MakeTabFrame()
    local btn   = MakeSideBtn(def.icon, def.label, def.order)
    tabs[def.name] = {frame=frame, btn=btn}
    btn.MouseButton1Click:Connect(function() SwitchTab(def.name) end)
end

-- ── UI builder helpers ────────────────────────────────────────
local function MakeHeader(parent, text, order)
    local lbl = Instance.new("TextLabel")
    lbl.Size               = UDim2.new(1, 0, 0, 16)
    lbl.BackgroundTransparency = 1
    lbl.Text               = text
    lbl.Font               = Enum.Font.GothamBold
    lbl.TextSize           = 10
    lbl.TextColor3         = Color3.fromRGB(90, 90, 90)
    lbl.TextXAlignment     = Enum.TextXAlignment.Left
    lbl.LayoutOrder        = order
    lbl.Parent             = parent
    local line = Instance.new("Frame")
    line.Size             = UDim2.new(1, 0, 0, 1)
    line.Position         = UDim2.new(0, 0, 1, 0)
    line.BackgroundColor3 = Color3.fromRGB(210, 210, 210)
    line.BorderSizePixel  = 0
    line.Parent           = lbl
end

local function MakeRow(parent, order)
    local row = Instance.new("Frame")
    row.Size             = UDim2.new(1, 0, 0, 26)
    row.BackgroundColor3 = Color3.new(1, 1, 1)
    row.BorderSizePixel  = 0
    row.LayoutOrder      = order
    row.Parent           = parent
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)
    local s = Instance.new("UIStroke")
    s.Color     = Color3.fromRGB(220, 220, 220)
    s.Thickness = 0.5
    s.Parent    = row
    local pad = Instance.new("UIPadding")
    pad.PaddingLeft   = UDim.new(0, 6)
    pad.PaddingRight  = UDim.new(0, 6)
    pad.PaddingTop    = UDim.new(0, 2)
    pad.PaddingBottom = UDim.new(0, 2)
    pad.Parent        = row
    return row
end

local function MakeLbl(parent, text, x, w)
    local lbl = Instance.new("TextLabel")
    lbl.Size               = UDim2.new(0, w, 1, 0)
    lbl.Position           = UDim2.new(0, x, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text               = text
    lbl.Font               = Enum.Font.Gotham
    lbl.TextSize           = 11
    lbl.TextColor3         = Color3.fromRGB(30, 30, 30)
    lbl.TextXAlignment     = Enum.TextXAlignment.Left
    lbl.Parent             = parent
    return lbl
end

local function MakeToggle(parent, labelText, initVal, order, callback)
    local row = MakeRow(parent, order)
    MakeLbl(row, labelText, 0, 170)
    local sw = Instance.new("TextButton")
    sw.Size             = UDim2.new(0, 34, 0, 16)
    sw.Position         = UDim2.new(1, -34, 0.5, -8)
    sw.Text             = ""
    sw.AutoButtonColor  = false
    sw.BackgroundColor3 = initVal and Color3.fromRGB(0,103,192) or Color3.fromRGB(158,158,158)
    sw.BorderSizePixel  = 0
    sw.Parent           = row
    Instance.new("UICorner", sw).CornerRadius = UDim.new(1, 0)
    local knob = Instance.new("Frame")
    knob.Size             = UDim2.new(0, 12, 0, 12)
    knob.Position         = initVal and UDim2.new(1,-14,0.5,-6) or UDim2.new(0,2,0.5,-6)
    knob.BackgroundColor3 = Color3.new(1, 1, 1)
    knob.BorderSizePixel  = 0
    knob.Parent           = sw
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)
    local state = initVal
    sw.MouseButton1Click:Connect(function()
        state = not state
        sw.BackgroundColor3 = state and Color3.fromRGB(0,103,192) or Color3.fromRGB(158,158,158)
        knob.Position       = state and UDim2.new(1,-14,0.5,-6) or UDim2.new(0,2,0.5,-6)
        if callback then callback(state) end
    end)
end

local function MakeSlider(parent, labelText, min, max, initVal, suffix, order, callback)
    local row = MakeRow(parent, order)
    MakeLbl(row, labelText, 0, 90)
    local valLbl = Instance.new("TextLabel")
    valLbl.Size               = UDim2.new(0, 40, 1, 0)
    valLbl.Position           = UDim2.new(1, -40, 0, 0)
    valLbl.BackgroundTransparency = 1
    valLbl.Text               = tostring(initVal) .. suffix
    valLbl.Font               = Enum.Font.GothamBold
    valLbl.TextSize           = 11
    valLbl.TextColor3         = Color3.fromRGB(0, 103, 192)
    valLbl.TextXAlignment     = Enum.TextXAlignment.Right
    valLbl.Parent             = row
    local track = Instance.new("Frame")
    track.Size             = UDim2.new(1, -140, 0, 3)
    track.Position         = UDim2.new(0, 94, 0.5, -1)
    track.BackgroundColor3 = Color3.fromRGB(200, 200, 200)
    track.BorderSizePixel  = 0
    track.Parent           = row
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)
    local ratio = (initVal - min) / (max - min)
    local fill = Instance.new("Frame")
    fill.Size             = UDim2.new(ratio, 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(0, 103, 192)
    fill.BorderSizePixel  = 0
    fill.Parent           = track
    Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
    local thumb = Instance.new("TextButton")
    thumb.Size             = UDim2.new(0, 13, 0, 13)
    thumb.Position         = UDim2.new(ratio, -6, 0.5, -6)
    thumb.BackgroundColor3 = Color3.new(1, 1, 1)
    thumb.Text             = ""
    thumb.AutoButtonColor  = false
    thumb.BorderSizePixel  = 0
    thumb.Parent           = track
    Instance.new("UICorner", thumb).CornerRadius = UDim.new(1, 0)
    local ts = Instance.new("UIStroke"); ts.Color=Color3.fromRGB(0,103,192); ts.Thickness=1.5; ts.Parent=thumb
    local dragging = false
    thumb.MouseButton1Down:Connect(function() dragging = true end)
    UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then
            local abs = track.AbsolutePosition.X
            local w2  = track.AbsoluteSize.X
            local t2  = math.clamp((i.Position.X - abs) / w2, 0, 1)
            local val = math.round(min + t2 * (max - min))
            fill.Size      = UDim2.new(t2, 0, 1, 0)
            thumb.Position = UDim2.new(t2, -6, 0.5, -6)
            valLbl.Text    = tostring(val) .. suffix
            if callback then callback(val) end
        end
    end)
end

local function MakeDropdown(parent, labelText, options, initIdx, order, callback)
    local row = MakeRow(parent, order)
    MakeLbl(row, labelText, 0, 90)
    local sel = Instance.new("TextButton")
    sel.Size             = UDim2.new(1, -98, 1, -4)
    sel.Position         = UDim2.new(0, 94, 0, 2)
    sel.BackgroundColor3 = Color3.new(1, 1, 1)
    sel.Text             = options[initIdx] .. " ▾"
    sel.Font             = Enum.Font.Gotham
    sel.TextSize         = 10
    sel.TextColor3       = Color3.fromRGB(30, 30, 30)
    sel.BorderSizePixel  = 0
    sel.AutoButtonColor  = false
    sel.Parent           = row
    Instance.new("UICorner", sel).CornerRadius = UDim.new(0, 3)
    local ss = Instance.new("UIStroke"); ss.Color=Color3.fromRGB(220,220,220); ss.Thickness=0.5; ss.Parent=sel
    local idx = initIdx
    sel.MouseButton1Click:Connect(function()
        idx = idx % #options + 1
        sel.Text = options[idx] .. " ▾"
        if callback then callback(idx, options[idx]) end
    end)
end

-- ── Aimbot tab ───────────────────────────────────────────────
local at = tabs["aimbot"].frame
local ao = 0; local function an() ao+=1; return ao end
MakeHeader(at,"Bật / tắt",an())
MakeToggle(at,"Aimbot",CFG.AimbotEnabled,an(),function(v) CFG.AimbotEnabled=v end)
MakeHeader(at,"Phạm vi",an())
MakeSlider(at,"FOV",10,180,CFG.AimbotFOV,"°",an(),function(v) CFG.AimbotFOV=v; fovCircle.Radius=v end)
MakeSlider(at,"Tầm bắn",0,1000,CFG.AimbotRange,"m",an(),function(v) CFG.AimbotRange=v end)
MakeHeader(at,"Điều kiện",an())
MakeDropdown(at,"Bắn khi",{"Chỉ khi bắn","Giữ chuột phải","Tự động","Luôn luôn"},1,an(),function(i)
    local m={"OnShoot","RightHold","Auto","Always"}; CFG.AimbotCondition=m[i] end)
MakeDropdown(at,"Chế độ",{"Gần tâm ngắm","Yếu nhất","Gần nhất","Xa nhất"},1,an(),function(i)
    local m={"NearestCrosshair","Weakest","Nearest","Farthest"}; CFG.AimbotMode=m[i] end)
MakeDropdown(at,"Bắn vào",{"Đầu","Thân","Chân","Tay"},1,an(),function(i)
    local m={"Head","HumanoidRootPart","LeftFoot","LeftHand"}; CFG.AimbotHitPart=m[i] end)
MakeHeader(at,"Pro Aim",an())
MakeToggle(at,"Hiện vòng FOV",CFG.ShowFOVCircle,an(),function(v) CFG.ShowFOVCircle=v end)
MakeSlider(at,"Reaction (ms)",0,300,CFG.AimbotReactionMs,"ms",an(),function(v) CFG.AimbotReactionMs=v end)
MakeSlider(at,"Overshoot",0,10,2,"",an(),function(v) CFG.AimbotOvershoot=v/10 end)
MakeSlider(at,"Jitter",0,10,2,"",an(),function(v) CFG.AimbotJitter=v*0.6 end)
MakeSlider(at,"Ease speed",1,10,3,"",an(),function(v)
    CFG.AimbotEaseIn  = v/100
    CFG.AimbotEaseOut = v/10 * 0.55
end)

-- ── Visual tab ───────────────────────────────────────────────
local vt = tabs["visual"].frame
local vo = 0; local function vn() vo+=1; return vo end
MakeHeader(vt,"Bật / tắt",vn())
MakeToggle(vt,"Visual ESP",CFG.VisualEnabled,vn(),function(v) CFG.VisualEnabled=v end)
MakeHeader(vt,"Phạm vi",vn())
MakeSlider(vt,"Tầm ESP",0,1000,CFG.ESPRange,"m",vn(),function(v) CFG.ESPRange=v end)
MakeHeader(vt,"ESP",vn())
MakeToggle(vt,"Đường ESP (top→enemy)",CFG.LineESP,vn(),function(v) CFG.LineESP=v end)
MakeToggle(vt,"Hộp ESP",CFG.BoxESP,vn(),function(v) CFG.BoxESP=v end)
MakeToggle(vt,"Tên + khoảng cách",CFG.NameESP,vn(),function(v) CFG.NameESP=v end)
MakeToggle(vt,"Thanh máu",CFG.HealthESP,vn(),function(v) CFG.HealthESP=v end)
MakeToggle(vt,"Khung xương",CFG.SkeletonESP,vn(),function(v) CFG.SkeletonESP=v end)
MakeToggle(vt,"Highlight (glow)",CFG.HighlightESP,vn(),function(v) CFG.HighlightESP=v end)
MakeHeader(vt,"Màu sắc",vn())
MakeDropdown(vt,"Màu enemy",{"Đỏ","Trắng","Vàng","Cam"},1,vn(),function(i)
    local m={Color3.fromRGB(255,68,68),Color3.new(1,1,1),Color3.fromRGB(255,220,0),Color3.fromRGB(255,140,0)}
    CFG.ColEnemy=m[i] end)

-- ── Misc tab ─────────────────────────────────────────────────
local mt = tabs["misc"].frame
local mo = 0; local function mn() mo+=1; return mo end
MakeHeader(mt,"FPS",mn())
MakeToggle(mt,"FPS Boost (đồ họa thấp nhất)",CFG.FPSBoost,mn(),function(v) CFG.FPSBoost=v; ApplyGraphics() end)
MakeDropdown(mt,"Đồ họa",{"Thấp nhất","Thấp","Trung bình","Cao","Tối đa"},1,mn(),function(i)
    CFG.GraphicsQuality=i*2-1; if not CFG.FPSBoost then ApplyGraphics() end end)
MakeSlider(mt,"Giới hạn FPS",30,240,144,"",mn(),function(v) CFG.FPSCap=v end)
MakeHeader(mt,"Chuyển động",mn())
MakeToggle(mt,"Speed hack",CFG.SpeedHack,mn(),function(v) CFG.SpeedHack=v; ApplySpeed() end)
MakeSlider(mt,"Hệ số speed",10,50,10,"x",mn(),function(v) CFG.SpeedFactor=v/10; ApplySpeed() end)
MakeToggle(mt,"Infinite jump",CFG.InfJump,mn(),function(v) CFG.InfJump=v; ApplySpeed() end)
MakeToggle(mt,"No clip",CFG.NoClip,mn(),function(v) CFG.NoClip=v; ApplyNoClip() end)

-- ── Settings tab ─────────────────────────────────────────────
local st2 = tabs["settings"].frame
local so = 0; local function sn() so+=1; return so end
MakeHeader(st2,"Phím tắt",sn())
for _, kr in ipairs({{"Mở menu","Insert"},{"Aimbot","F1"},{"Visual","F2"},{"FPS Boost","F3"}}) do
    local row = MakeRow(st2, sn())
    MakeLbl(row, kr[1], 0, 170)
    local chip = Instance.new("TextLabel")
    chip.Size             = UDim2.new(0, 50, 1, -4)
    chip.Position         = UDim2.new(1, -52, 0, 2)
    chip.BackgroundColor3 = Color3.fromRGB(229, 237, 248)
    chip.Text             = kr[2]
    chip.Font             = Enum.Font.GothamBold
    chip.TextSize         = 10
    chip.TextColor3       = Color3.fromRGB(0, 103, 192)
    chip.BorderSizePixel  = 0
    chip.Parent           = row
    Instance.new("UICorner", chip).CornerRadius = UDim.new(0, 9)
end
MakeHeader(st2,"Thông tin",sn())
local ir = MakeRow(st2, sn())
MakeLbl(ir,"Phiên bản",0,120)
local ver = Instance.new("TextLabel")
ver.Size=UDim2.new(0,80,1,0); ver.Position=UDim2.new(1,-80,0,0)
ver.BackgroundTransparency=1; ver.Text="v2.2.0"; ver.Font=Enum.Font.Gotham
ver.TextSize=10; ver.TextColor3=Color3.fromRGB(150,150,150); ver.TextXAlignment=Enum.TextXAlignment.Right
ver.Parent=ir

-- ── Toggle / drag ────────────────────────────────────────────
local menuOpen = false
local function ToggleMenu(open)
    menuOpen = open
    MenuFrame.Visible = open
    if open and not activeTab then SwitchTab("aimbot") end
end

OrbBtn.MouseButton1Click:Connect(function() ToggleMenu(not menuOpen) end)
CloseBtn.MouseButton1Click:Connect(function() ToggleMenu(false) end)
MinBtn.MouseButton1Click:Connect(function()
    ContentFrame.Visible = not ContentFrame.Visible
    StatusBar.Visible    = ContentFrame.Visible
    Sidebar.Visible      = ContentFrame.Visible
end)

local draggingMenu, dragStart, startPos = false, nil, nil
TitleBar.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then
        draggingMenu = true; dragStart = i.Position; startPos = MenuFrame.Position
    end
end)
TitleBar.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then draggingMenu = false end
end)
UserInputService.InputChanged:Connect(function(i)
    if draggingMenu and i.UserInputType == Enum.UserInputType.MouseMovement then
        local d = i.Position - dragStart
        MenuFrame.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + d.X,
            startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)

-- ── Hotkeys ──────────────────────────────────────────────────
UserInputService.InputBegan:Connect(function(i, gp)
    if gp then return end
    if     i.KeyCode == Enum.KeyCode.Insert then ToggleMenu(not menuOpen)
    elseif i.KeyCode == Enum.KeyCode.F1     then CFG.AimbotEnabled = not CFG.AimbotEnabled
    elseif i.KeyCode == Enum.KeyCode.F2     then CFG.VisualEnabled  = not CFG.VisualEnabled
    elseif i.KeyCode == Enum.KeyCode.F3     then CFG.FPSBoost = not CFG.FPSBoost; ApplyGraphics()
    end
end)

-- ── Main render loop ─────────────────────────────────────────
SwitchTab("aimbot")
ToggleMenu(true)

RunService.RenderStepped:Connect(function()
    -- Orb FPS
    local fs = string.format("%.1ffps", fpsValue)
    FpsLabel.Text = fs
    StatusText.Text = "FPS: " .. fpsValue .. "  |  Rivals  |  ✓ Injected"
    FpsLabel.TextColor3 =
        fpsValue > 80 and Color3.fromRGB(80,220,80) or
        fpsValue > 50 and Color3.fromRGB(220,200,60) or
        Color3.fromRGB(220,80,80)

    local vp     = Camera.ViewportSize
    local center = Vector2.new(vp.X/2, vp.Y/2)
    local lineTop = Vector2.new(vp.X/2, 0)

    fovCircle.Position = center
    fovCircle.Radius   = CFG.AimbotFOV
    fovCircle.Visible  = CFG.ShowFOVCircle and CFG.AimbotEnabled

    -- Pro Aim
    ProAimStep()

    local localChar = lp.Character
    local localRoot = localChar and GetRoot(localChar)

    for _, player in ipairs(Players:GetPlayers()) do
        if player == lp then continue end
        if not CFG.VisualEnabled then HideESP(pool[player]); continue end
        local char = player.Character
        local root = char and GetRoot(char)
        local hum  = char and GetHum(char)
        if not char or not root or not hum or hum.Health <= 0 then
            HideESP(pool[player]); continue
        end
        local dist = localRoot and (root.Position - localRoot.Position).Magnitude or math.huge
        if dist > CFG.ESPRange then HideESP(pool[player]); continue end
        local sp, inView = W2S(root.Position)
        if not inView then HideESP(pool[player]); continue end

        local t = EnsureESP(player)

        t.line.From = lineTop; t.line.To = sp
        t.line.Color = CFG.ColEnemy; t.line.Visible = CFG.LineESP

        DrawBox(t, char, sp)

        if CFG.NameESP then
            t.name.Text     = player.DisplayName
            t.name.Position = sp - Vector2.new(0, 24)
            t.name.Visible  = true
            t.dist.Text     = "[" .. math.floor(dist) .. "m]"
            t.dist.Position = sp - Vector2.new(0, 12)
            t.dist.Visible  = true
        else
            t.name.Visible = false; t.dist.Visible = false
        end

        if CFG.HealthESP and hum.MaxHealth > 0 then
            local r = hum.Health / hum.MaxHealth
            local bh = 36; local bx = sp.X - 26
            t.hpBg.From = Vector2.new(bx, sp.Y-bh/2); t.hpBg.To = Vector2.new(bx, sp.Y+bh/2)
            t.hpFg.From = Vector2.new(bx, sp.Y+bh/2); t.hpFg.To = Vector2.new(bx, sp.Y+bh/2-bh*r)
            t.hpBg.Visible = true; t.hpFg.Visible = true
        else
            t.hpBg.Visible = false; t.hpFg.Visible = false
        end

        if CFG.SkeletonESP then DrawSkeleton(t, char) end

        if CFG.HighlightESP then
            if not t.highlight or not t.highlight.Parent then
                local hl = Instance.new("Highlight")
                hl.FillColor           = Color3.fromRGB(255, 68, 68)
                hl.OutlineColor        = Color3.new(1, 1, 1)
                hl.FillTransparency    = 0.5
                hl.OutlineTransparency = 0
                hl.Adornee = char; hl.Parent = char
                t.highlight = hl
            end
        else
            if t.highlight then t.highlight:Destroy(); t.highlight = nil end
        end
    end

    for p, _ in pairs(pool) do if not p.Parent then CleanESP(p) end end
end)

Players.PlayerRemoving:Connect(CleanESP)

-- ── Unload ───────────────────────────────────────────────────
local function Unload()
    fovCircle:Remove()
    for p, _ in pairs(pool) do CleanESP(p) end
    if noClipConn then noClipConn:Disconnect() end
    ScreenGui:Destroy()
end
