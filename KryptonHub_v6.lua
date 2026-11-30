-- ══════════════════════════════════════════════
--  KryptonHub v6  |  UI hoàn chỉnh + sửa module
-- ══════════════════════════════════════════════
local _GENV = (getgenv and getgenv()) or (getrenv and getrenv()) or _G
local function _pull(n) return rawget(_GENV,n) end

local writefile        = writefile        or _pull("writefile")
local gethui           = gethui           or _pull("gethui")
local syn              = syn              or _pull("syn")
local mousemoverel     = mousemoverel     or _pull("mousemoverel")
local mouse1move       = mouse1move       or _pull("mouse1move")
local identifyexecutor = identifyexecutor or _pull("identifyexecutor")
local rconsoleprint    = rconsoleprint    or _pull("rconsoleprint")

-- ── Debug ──────────────────────────────────────
local LOG = {}
local function dbg(tag,msg)
    local s="[Krypton]["..tag.."] "..tostring(msg)
    table.insert(LOG,s); pcall(print,s)
    if rconsoleprint then pcall(rconsoleprint,s.."\n") end
    if writefile then pcall(writefile,"KryptonHub_debug.txt",table.concat(LOG,"\n")) end
end
dbg("BOOT","executor="..(identifyexecutor and identifyexecutor() or "?")
    .."  placeId="..tostring(game.PlaceId))

-- ── Wait for game ──────────────────────────────
if not game:IsLoaded() then game.Loaded:Wait() end

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")
local lp = Players.LocalPlayer or Players:GetPropertyChangedSignal("LocalPlayer"):Wait() and Players.LocalPlayer
local lpgui; pcall(function() lpgui = lp:WaitForChild("PlayerGui",15) end)
local Camera = workspace.CurrentCamera

-- ── Config ─────────────────────────────────────
local CFG = {
    -- Aimbot
    AimbotEnabled    = false,
    AimbotFOV        = 71,
    AimbotRange      = 300,
    AimbotCondition  = "OnShoot",   -- OnShoot / RightHold / Auto / Always
    AimbotMode       = "NearestCrosshair", -- NearestCrosshair / Weakest / Nearest / Farthest
    AimbotHitPart    = "Head",
    ShowFOVCircle    = true,
    AimbotReactionMs = 80,
    AimbotOvershoot  = 0.18,
    AimbotJitter     = 1.2,
    AimbotEaseIn     = 0.12,
    AimbotEaseOut    = 0.55,
    -- Visual
    VisualEnabled    = true,
    LineESP          = true,
    NameESP          = true,
    HealthESP        = true,
    HighlightESP     = false,
    ESPRange         = 500,
    ColEnemy         = Color3.fromRGB(255,68,68),
    -- Misc
    FPSBoost         = false,
    GraphicsQuality  = 1,
    SpeedHack        = false,
    SpeedFactor      = 1.0,
    InfJump          = false,
    NoClip           = false,
}

-- ── Màu sắc ────────────────────────────────────
local R = {
    BG          = Color3.fromRGB(13, 8, 8),
    BG2         = Color3.fromRGB(22, 14, 14),
    BG3         = Color3.fromRGB(32, 20, 20),
    Sidebar     = Color3.fromRGB(17, 10, 10),
    Titlebar    = Color3.fromRGB(18, 10, 10),
    StatusBG    = Color3.fromRGB(15, 8, 8),
    Row         = Color3.fromRGB(26, 15, 15),
    RowHov      = Color3.fromRGB(36, 20, 20),
    Accent      = Color3.fromRGB(220, 30, 30),
    AccentHov   = Color3.fromRGB(255, 60, 60),
    AccentDim   = Color3.fromRGB(100, 12, 12),
    Border      = Color3.fromRGB(60, 18, 18),
    BorderLight = Color3.fromRGB(45, 15, 15),
    Text        = Color3.fromRGB(235, 225, 225),
    TextDim     = Color3.fromRGB(155, 135, 135),
    Off         = Color3.fromRGB(50, 35, 35),
    DropBG      = Color3.fromRGB(20, 10, 10),
}

-- ══════════════════════════════════════════════
--  Helpers
-- ══════════════════════════════════════════════
local function W2S(pos)
    local v,inView = Camera:WorldToViewportPoint(pos)
    return Vector2.new(v.X,v.Y), v.Z>0, v.Z
end
local function GetRoot(c) return c and c:FindFirstChild("HumanoidRootPart") end
local function GetHum(c)  return c and c:FindFirstChildOfClass("Humanoid") end
local function Alive(p)
    local c=p.Character; local h=GetHum(c)
    return c and h and h.Health>0
end
local function ScreenCenter()
    local v=Camera.ViewportSize; return Vector2.new(v.X/2,v.Y/2)
end

-- ── FPS counter ────────────────────────────────
local fpsValue,fpsCount,fpsTimer = 60,0,0
RunService.RenderStepped:Connect(function(dt)
    fpsCount=fpsCount+1; fpsTimer=fpsTimer+dt
    if fpsTimer>=0.5 then
        fpsValue=math.round(fpsCount/fpsTimer); fpsCount=0; fpsTimer=0
    end
end)

-- ══════════════════════════════════════════════
--  ScreenGui
-- ══════════════════════════════════════════════
local CoreGui = game:GetService("CoreGui")
-- Xóa cũ nếu có
for _,c in ipairs({CoreGui,gethui and gethui(),lpgui}) do
    if c then local o=c:FindFirstChild("KryptonHub"); if o then o:Destroy() end end
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name           = "KryptonHub"
ScreenGui.ResetOnSpawn   = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder   = 999

local function attachGui(sg)
    if pcall(function() sg.Parent=CoreGui end) and sg.Parent then
        dbg("GUI","CoreGui OK"); return end
    if gethui and pcall(function() sg.Parent=gethui() end) and sg.Parent then
        dbg("GUI","gethui OK"); return end
    if syn and syn.protect_gui then
        if pcall(function() syn.protect_gui(sg); sg.Parent=CoreGui end) and sg.Parent then
            dbg("GUI","syn OK"); return end
    end
    if lpgui and pcall(function() sg.Parent=lpgui end) and sg.Parent then
        dbg("GUI","PlayerGui fallback"); return end
    dbg("GUI","THẤT BẠI gắn ScreenGui!")
end
attachGui(ScreenGui)

-- ══════════════════════════════════════════════
--  ESP / Line pool
-- ══════════════════════════════════════════════
local ESPContainer = Instance.new("Frame")
ESPContainer.Size=UDim2.new(1,0,1,0); ESPContainer.BackgroundTransparency=1
ESPContainer.BorderSizePixel=0; ESPContainer.ZIndex=1; ESPContainer.Parent=ScreenGui
ESPContainer.Active=false

local pool={}
local function GetOrMakeTag(player)
    if pool[player] then return pool[player] end
    local t={}
    local bb=Instance.new("BillboardGui")
    bb.Name="KESP_"..player.Name; bb.Size=UDim2.new(0,120,0,36)
    bb.StudsOffset=Vector3.new(0,3,0); bb.AlwaysOnTop=true
    bb.ResetOnSpawn=false; bb.Enabled=false; t.billboard=bb
    local nl=Instance.new("TextLabel")
    nl.Size=UDim2.new(1,0,0.5,0); nl.BackgroundTransparency=1
    nl.Font=Enum.Font.GothamBold; nl.TextSize=13
    nl.TextColor3=Color3.new(1,1,1)
    nl.TextStrokeColor3=Color3.new(0,0,0); nl.TextStrokeTransparency=0.3
    nl.TextXAlignment=Enum.TextXAlignment.Center; nl.Parent=bb; t.nameLbl=nl
    local dl=Instance.new("TextLabel")
    dl.Size=UDim2.new(1,0,0.5,0); dl.Position=UDim2.new(0,0,0.5,0)
    dl.BackgroundTransparency=1; dl.Font=Enum.Font.Gotham; dl.TextSize=11
    dl.TextColor3=Color3.fromRGB(220,180,180)
    dl.TextStrokeColor3=Color3.new(0,0,0); dl.TextStrokeTransparency=0.3
    dl.TextXAlignment=Enum.TextXAlignment.Center; dl.Parent=bb; t.distLbl=dl
    local hl=Instance.new("Highlight")
    hl.FillColor=Color3.fromRGB(220,30,30); hl.OutlineColor=Color3.fromRGB(255,80,80)
    hl.FillTransparency=0.5; hl.OutlineTransparency=0; hl.Enabled=false; t.highlight=hl
    pool[player]=t; return t
end
local function AttachESP(player)
    local t=GetOrMakeTag(player); local char=player.Character; if not char then return end
    local head=char:FindFirstChild("Head")
    if head and t.billboard.Parent~=head then t.billboard.Parent=head end
    t.highlight.Adornee=char
    if t.highlight.Parent~=char then t.highlight.Parent=char end
end
local function HideESP(player)
    local t=pool[player]; if not t then return end
    if t.billboard then t.billboard.Enabled=false end
    if t.highlight  then t.highlight.Enabled=false end
end
local function CleanESP(player)
    local t=pool[player]; if not t then return end
    if t.billboard and t.billboard.Parent then t.billboard:Destroy() end
    if t.highlight  and t.highlight.Parent  then t.highlight:Destroy() end
    pool[player]=nil
end

-- ── FOV Circle ─────────────────────────────────
local FOVFrame=Instance.new("Frame")
FOVFrame.AnchorPoint=Vector2.new(0.5,0.5); FOVFrame.BackgroundTransparency=1
FOVFrame.BorderSizePixel=0; FOVFrame.ZIndex=5; FOVFrame.Parent=ScreenGui
Instance.new("UICorner",FOVFrame).CornerRadius=UDim.new(1,0)
local FOVStroke=Instance.new("UIStroke")
FOVStroke.Color=Color3.fromRGB(220,30,30); FOVStroke.Thickness=1.4; FOVStroke.Parent=FOVFrame
local function UpdateFOVCircle()
    local px=CFG.AimbotFOV*2
    FOVFrame.Size=UDim2.new(0,px,0,px); FOVFrame.Position=UDim2.new(0.5,0,0.5,0)
    FOVFrame.Visible=CFG.ShowFOVCircle and CFG.AimbotEnabled
end

-- ── Line ESP ───────────────────────────────────
local linePool={}
local function GetLine(player)
    if linePool[player] then return linePool[player] end
    local f=Instance.new("Frame"); f.AnchorPoint=Vector2.new(0,0.5)
    f.BackgroundColor3=CFG.ColEnemy; f.BorderSizePixel=0; f.ZIndex=2
    f.Parent=ESPContainer; linePool[player]=f; return f
end
local function DrawLine(player,from,to)
    local f=GetLine(player)
    local dx=to.X-from.X; local dy=to.Y-from.Y
    local len=math.sqrt(dx*dx+dy*dy)
    f.Position=UDim2.new(0,from.X,0,from.Y); f.Size=UDim2.new(0,len,0,1)
    f.Rotation=math.deg(math.atan2(dy,dx)); f.BackgroundColor3=CFG.ColEnemy
    f.Visible=CFG.LineESP and CFG.VisualEnabled
end
local function HideLine(p) local f=linePool[p]; if f then f.Visible=false end end
local function CleanLine(p) local f=linePool[p]; if f then f:Destroy(); linePool[p]=nil end end

-- ══════════════════════════════════════════════
--  Aimbot
-- ══════════════════════════════════════════════
local aimState={target=nil,reactionEnd=0,phase="idle",overshootDone=false,velocity=Vector2.zero}
local aimTotalDist=0; local RNG=Random.new()
local function RandJitter(mag) return Vector2.new((RNG:NextNumber()*2-1)*mag,(RNG:NextNumber()*2-1)*mag*0.6) end
local function EasedAlpha(d,total) local t=1-math.clamp(d/math.max(total,1),0,1); return t*t*(3-2*t) end
local function SelectTarget()
    local best,bestScore=nil,math.huge
    for _,p in ipairs(Players:GetPlayers()) do
        if p~=lp and Alive(p) then
            local root=GetRoot(p.Character)
            if root then
                local dist=(root.Position-Camera.CFrame.Position).Magnitude
                if dist<=CFG.AimbotRange then
                    local sp,inView=W2S(root.Position)
                    if inView then
                        local fovDist=(sp-ScreenCenter()).Magnitude
                        if fovDist<=CFG.AimbotFOV then
                            local hum=GetHum(p.Character)
                            local score=CFG.AimbotMode=="NearestCrosshair" and fovDist
                                or CFG.AimbotMode=="Weakest" and (hum and hum.Health or math.huge)
                                or CFG.AimbotMode=="Farthest" and -dist or dist
                            if score<bestScore then bestScore=score; best=p end
                        end
                    end
                end
            end
        end
    end
    return best
end
local function ShouldAim()
    if CFG.AimbotCondition=="Always" or CFG.AimbotCondition=="Auto" then return true end
    if CFG.AimbotCondition=="RightHold" then
        return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
    end
    return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
end
local function ProAimStep()
    if not CFG.AimbotEnabled or not ShouldAim() then aimState.phase="idle"; aimState.target=nil; return end
    local tgt=SelectTarget()
    if tgt~=aimState.target then
        aimState.target=tgt; aimState.phase=tgt and "reacting" or "idle"
        aimState.reactionEnd=tick()+CFG.AimbotReactionMs/1000
        aimState.overshootDone=false; aimState.velocity=Vector2.zero
        if tgt then
            local part=tgt.Character:FindFirstChild(CFG.AimbotHitPart) or tgt.Character:FindFirstChild("Head")
            if part then local sp,inV=W2S(part.Position); if inV then aimTotalDist=(sp-ScreenCenter()).Magnitude end end
        end
        return
    end
    if not tgt or aimState.phase=="idle" then return end
    if aimState.phase=="reacting" then
        if tick()<aimState.reactionEnd then return end; aimState.phase="moving"
    end
    local char=tgt.Character; if not char then aimState.phase="idle"; return end
    local part=char:FindFirstChild(CFG.AimbotHitPart) or char:FindFirstChild("Head"); if not part then return end
    local sp,inView=W2S(part.Position); if not inView then aimState.phase="idle"; return end
    local delta=sp-ScreenCenter(); local distPx=delta.Magnitude
    if distPx<1.5 then aimState.phase="idle"; return end
    local eased=EasedAlpha(distPx,aimTotalDist)
    local lerpSpeed=CFG.AimbotEaseIn+(CFG.AimbotEaseOut-CFG.AimbotEaseIn)*eased
    local ovBias=Vector2.zero
    if not aimState.overshootDone and eased>0.65 then
        aimState.overshootDone=true; ovBias=delta.Unit*(distPx*CFG.AimbotOvershoot)
    end
    local jitter=RandJitter(CFG.AimbotJitter*(1-eased))
    local move=(delta+ovBias)*lerpSpeed+jitter
    if move.Magnitude>40 then move=move.Unit*40 end
    aimState.velocity=aimState.velocity*0.3+move*0.7
    if mousemoverel then mousemoverel(aimState.velocity.X,aimState.velocity.Y)
    elseif mouse1move then mouse1move(aimState.velocity.X,aimState.velocity.Y) end
end

-- ── Graphics / Speed / NoClip ──────────────────
local settingsService; pcall(function() settingsService=UserSettings():GetService("UserGameSettings") end)
local function ApplyGraphics()
    if not settingsService then return end
    pcall(function()
        local lvl=CFG.FPSBoost and Enum.SavedQualitySetting.QualityLevel1
            or Enum.SavedQualitySetting["QualityLevel"..CFG.GraphicsQuality]
        if lvl then settingsService.SavedQualityLevel=lvl end
    end)
end
local _origWalk,_origJump=16,50
local noClipConn
local function ApplySpeed()
    local char=lp.Character; local hum=char and GetHum(char); if not hum then return end
    hum.WalkSpeed=CFG.SpeedHack and (_origWalk*CFG.SpeedFactor) or _origWalk
    hum.JumpPower=CFG.InfJump and 999 or _origJump
end
local function ApplyNoClip()
    if noClipConn then noClipConn:Disconnect(); noClipConn=nil end
    if not CFG.NoClip then
        local c=lp.Character; if c then
            for _,p in ipairs(c:GetDescendants()) do if p:IsA("BasePart") then p.CanCollide=true end end
        end; return
    end
    noClipConn=RunService.Stepped:Connect(function()
        local c=lp.Character; if not c then return end
        for _,p in ipairs(c:GetDescendants()) do if p:IsA("BasePart") then p.CanCollide=false end end
    end)
end

-- ══════════════════════════════════════════════
--  UI BUILD
-- ══════════════════════════════════════════════

-- ─── Orb (toggle button) ───────────────────────
local OrbFrame=Instance.new("Frame")
OrbFrame.Size=UDim2.new(0,138,0,44); OrbFrame.Position=UDim2.new(0,12,0,12)
OrbFrame.BackgroundColor3=R.BG; OrbFrame.BackgroundTransparency=0.05
OrbFrame.BorderSizePixel=0; OrbFrame.ZIndex=50; OrbFrame.Parent=ScreenGui  -- ZIndex 50 = luôn trên cùng
Instance.new("UICorner",OrbFrame).CornerRadius=UDim.new(1,0)
local OrbStroke=Instance.new("UIStroke")
OrbStroke.Color=R.Accent; OrbStroke.Thickness=1.3; OrbStroke.Transparency=0.3; OrbStroke.Parent=OrbFrame

local LogoCircle=Instance.new("Frame")
LogoCircle.Size=UDim2.new(0,44,0,44); LogoCircle.Position=UDim2.new(0,0,0,0)
LogoCircle.BackgroundColor3=R.Accent; LogoCircle.BorderSizePixel=0
LogoCircle.ClipsDescendants=true; LogoCircle.ZIndex=51; LogoCircle.Parent=OrbFrame
Instance.new("UICorner",LogoCircle).CornerRadius=UDim.new(1,0)
local cg=Instance.new("UIGradient")
cg.Color=ColorSequence.new{ColorSequenceKeypoint.new(0,Color3.fromRGB(255,60,60)),ColorSequenceKeypoint.new(1,Color3.fromRGB(140,10,10))}
cg.Rotation=135; cg.Parent=LogoCircle

local KLogo=Instance.new("TextLabel")
KLogo.Size=UDim2.new(1,0,1,0); KLogo.BackgroundTransparency=1
KLogo.Text="K"; KLogo.Font=Enum.Font.GothamBold; KLogo.TextSize=22
KLogo.TextColor3=Color3.fromRGB(255,215,215); KLogo.TextXAlignment=Enum.TextXAlignment.Center
KLogo.TextYAlignment=Enum.TextYAlignment.Center; KLogo.ZIndex=52; KLogo.Parent=LogoCircle

local FpsLabel=Instance.new("TextLabel")
FpsLabel.Size=UDim2.new(1,-52,0,20); FpsLabel.Position=UDim2.new(0,50,0,5)
FpsLabel.BackgroundTransparency=1; FpsLabel.Text="60 fps"
FpsLabel.Font=Enum.Font.GothamBold; FpsLabel.TextSize=14
FpsLabel.TextColor3=Color3.fromRGB(80,220,80)
FpsLabel.TextXAlignment=Enum.TextXAlignment.Left; FpsLabel.ZIndex=51; FpsLabel.Parent=OrbFrame

local SubLabel=Instance.new("TextLabel")
SubLabel.Size=UDim2.new(1,-52,0,14); SubLabel.Position=UDim2.new(0,50,0,24)
SubLabel.BackgroundTransparency=1; SubLabel.Text="Krypton Hub"
SubLabel.Font=Enum.Font.Gotham; SubLabel.TextSize=10
SubLabel.TextColor3=R.TextDim; SubLabel.TextXAlignment=Enum.TextXAlignment.Left
SubLabel.ZIndex=51; SubLabel.Parent=OrbFrame

local OrbBtn=Instance.new("TextButton")
OrbBtn.Size=UDim2.new(1,0,1,0); OrbBtn.BackgroundTransparency=1
OrbBtn.Text=""; OrbBtn.ZIndex=55; OrbBtn.Parent=OrbFrame  -- ZIndex cao nhất trong Orb

-- ─── Menu Frame ────────────────────────────────
local MenuFrame=Instance.new("Frame")
MenuFrame.Size=UDim2.new(0,370,0,490); MenuFrame.Position=UDim2.new(0,12,0,64)
MenuFrame.BackgroundColor3=R.BG; MenuFrame.BorderSizePixel=0
MenuFrame.Visible=false; MenuFrame.ZIndex=20; MenuFrame.Parent=ScreenGui
Instance.new("UICorner",MenuFrame).CornerRadius=UDim.new(0,8)
local MS=Instance.new("UIStroke"); MS.Color=R.Border; MS.Thickness=1; MS.Parent=MenuFrame

-- Shadow (Active=false để không chặn click)
local Shadow=Instance.new("Frame")
Shadow.Size=UDim2.new(1,12,1,12); Shadow.Position=UDim2.new(0,-6,0,6)
Shadow.BackgroundColor3=Color3.new(0,0,0); Shadow.BackgroundTransparency=0.6
Shadow.BorderSizePixel=0; Shadow.ZIndex=19; Shadow.Active=false; Shadow.Parent=MenuFrame
Instance.new("UICorner",Shadow).CornerRadius=UDim.new(0,10)

-- TitleBar
local TitleBar=Instance.new("Frame")
TitleBar.Size=UDim2.new(1,0,0,32); TitleBar.BackgroundColor3=R.Titlebar
TitleBar.BorderSizePixel=0; TitleBar.ZIndex=21; TitleBar.Parent=MenuFrame
Instance.new("UICorner",TitleBar).CornerRadius=UDim.new(0,8)
-- patch corner bottom
local TFill=Instance.new("Frame")
TFill.Size=UDim2.new(1,0,0.5,0); TFill.Position=UDim2.new(0,0,0.5,0)
TFill.BackgroundColor3=R.Titlebar; TFill.BorderSizePixel=0; TFill.ZIndex=21; TFill.Parent=TitleBar
-- separator line
local TLine=Instance.new("Frame"); TLine.Size=UDim2.new(1,0,0,1); TLine.Position=UDim2.new(0,0,1,-1)
TLine.BackgroundColor3=R.Border; TLine.BorderSizePixel=0; TLine.ZIndex=22; TLine.Parent=TitleBar

local TitleText=Instance.new("TextLabel")
TitleText.Size=UDim2.new(1,-110,1,0); TitleText.Position=UDim2.new(0,12,0,0)
TitleText.BackgroundTransparency=1; TitleText.Text="✦ Krypton Hub"
TitleText.Font=Enum.Font.GothamBold; TitleText.TextSize=12
TitleText.TextColor3=R.Text; TitleText.TextXAlignment=Enum.TextXAlignment.Left
TitleText.ZIndex=22; TitleText.Parent=TitleBar

-- Window buttons
local function MakeWinBtn(icon,posX,hCol)
    local b=Instance.new("TextButton")
    b.Size=UDim2.new(0,30,1,-6); b.Position=UDim2.new(1,posX,0,3)
    b.BackgroundTransparency=1; b.Text=icon; b.Font=Enum.Font.GothamBold
    b.TextSize=11; b.TextColor3=R.TextDim; b.AutoButtonColor=false; b.ZIndex=23; b.Parent=TitleBar
    Instance.new("UICorner",b).CornerRadius=UDim.new(0,4)
    b.MouseEnter:Connect(function() b.BackgroundTransparency=0; b.BackgroundColor3=hCol end)
    b.MouseLeave:Connect(function() b.BackgroundTransparency=1 end)
    return b
end
local MinBtn   = MakeWinBtn("─",-68, R.BG3)
local CloseBtn = MakeWinBtn("✕",-36, Color3.fromRGB(160,20,20))
CloseBtn.MouseEnter:Connect(function() CloseBtn.TextColor3=Color3.new(1,1,1) end)
CloseBtn.MouseLeave:Connect(function() CloseBtn.TextColor3=R.TextDim end)

-- ─── Sidebar ───────────────────────────────────
local Sidebar=Instance.new("Frame")
Sidebar.Size=UDim2.new(0,100,1,-54); Sidebar.Position=UDim2.new(0,0,0,32)
Sidebar.BackgroundColor3=R.Sidebar; Sidebar.BorderSizePixel=0; Sidebar.ZIndex=21; Sidebar.Parent=MenuFrame
-- separator
local SL=Instance.new("Frame"); SL.Size=UDim2.new(0,1,1,0); SL.Position=UDim2.new(1,-1,0,0)
SL.BackgroundColor3=R.Border; SL.BorderSizePixel=0; SL.ZIndex=22; SL.Parent=Sidebar

local SideLayout=Instance.new("UIListLayout")
SideLayout.SortOrder=Enum.SortOrder.LayoutOrder; SideLayout.Padding=UDim.new(0,2); SideLayout.Parent=Sidebar
local SidePad=Instance.new("UIPadding")
SidePad.PaddingTop=UDim.new(0,6); SidePad.PaddingLeft=UDim.new(0,4)
SidePad.PaddingRight=UDim.new(0,4); SidePad.Parent=Sidebar

-- ─── Content (ScrollingFrame) ──────────────────
local ContentFrame=Instance.new("ScrollingFrame")
ContentFrame.Size=UDim2.new(1,-100,1,-54); ContentFrame.Position=UDim2.new(0,100,0,32)
ContentFrame.BackgroundColor3=R.BG; ContentFrame.BorderSizePixel=0
ContentFrame.ScrollBarThickness=3; ContentFrame.ScrollBarImageColor3=R.AccentDim
ContentFrame.CanvasSize=UDim2.new(0,0,0,0); ContentFrame.AutomaticCanvasSize=Enum.AutomaticSize.Y
ContentFrame.ZIndex=21; ContentFrame.Parent=MenuFrame
local CL=Instance.new("UIListLayout"); CL.SortOrder=Enum.SortOrder.LayoutOrder
CL.Padding=UDim.new(0,0); CL.Parent=ContentFrame
local CP=Instance.new("UIPadding"); CP.PaddingLeft=UDim.new(0,8); CP.PaddingRight=UDim.new(0,8)
CP.PaddingTop=UDim.new(0,6); CP.PaddingBottom=UDim.new(0,6); CP.Parent=ContentFrame

-- ─── Status Bar ────────────────────────────────
local StatusBar=Instance.new("Frame")
StatusBar.Size=UDim2.new(1,0,0,22); StatusBar.Position=UDim2.new(0,0,1,-22)
StatusBar.BackgroundColor3=R.StatusBG; StatusBar.BorderSizePixel=0; StatusBar.ZIndex=22; StatusBar.Parent=MenuFrame
local STL=Instance.new("Frame"); STL.Size=UDim2.new(1,0,0,1)
STL.BackgroundColor3=R.Border; STL.BorderSizePixel=0; STL.ZIndex=23; STL.Parent=StatusBar
local StatusText=Instance.new("TextLabel")
StatusText.Size=UDim2.new(1,-10,1,0); StatusText.Position=UDim2.new(0,8,0,0)
StatusText.BackgroundTransparency=1; StatusText.Text="FPS: 60  |  Rivals  |  ✓ OK"
StatusText.Font=Enum.Font.Gotham; StatusText.TextSize=10; StatusText.TextColor3=R.TextDim
StatusText.TextXAlignment=Enum.TextXAlignment.Left; StatusText.ZIndex=23; StatusText.Parent=StatusBar

-- ══════════════════════════════════════════════
--  Tab system
-- ══════════════════════════════════════════════
local tabs={}; local activeTab=nil

-- SideBtn với icon + label hiển thị đúng
local function MakeSideBtn(icon,label,order)
    local btn=Instance.new("TextButton")
    btn.Size=UDim2.new(1,0,0,56); btn.BackgroundColor3=R.Sidebar
    btn.BorderSizePixel=0; btn.Text=""; btn.LayoutOrder=order
    btn.AutoButtonColor=false; btn.ZIndex=22; btn.Parent=Sidebar
    Instance.new("UICorner",btn).CornerRadius=UDim.new(0,5)
    -- Icon
    local ic=Instance.new("TextLabel")
    ic.Size=UDim2.new(1,0,0,24); ic.Position=UDim2.new(0,0,0,7)
    ic.BackgroundTransparency=1; ic.Text=icon
    ic.Font=Enum.Font.GothamBold; ic.TextSize=18
    ic.TextColor3=R.TextDim; ic.TextXAlignment=Enum.TextXAlignment.Center
    ic.ZIndex=23; ic.Parent=btn
    -- Label (tên module) — TextScaled để không bị cắt
    local lbl=Instance.new("TextLabel")
    lbl.Size=UDim2.new(1,-4,0,15); lbl.Position=UDim2.new(0,2,0,33)
    lbl.BackgroundTransparency=1; lbl.Text=label
    lbl.Font=Enum.Font.Gotham; lbl.TextSize=10
    lbl.TextColor3=R.TextDim; lbl.TextXAlignment=Enum.TextXAlignment.Center
    lbl.TextTruncate=Enum.TextTruncate.None   -- FIX: không cắt tên
    lbl.ZIndex=23; lbl.Parent=btn
    return btn, ic, lbl
end

-- TabFrame — mỗi tab là 1 frame riêng bên trong ContentFrame
local function MakeTabFrame()
    local f=Instance.new("Frame"); f.Size=UDim2.new(1,0,0,0)
    f.AutomaticSize=Enum.AutomaticSize.Y; f.BackgroundTransparency=1
    f.Visible=false; f.ZIndex=22; f.Parent=ContentFrame
    local lay=Instance.new("UIListLayout"); lay.SortOrder=Enum.SortOrder.LayoutOrder
    lay.Padding=UDim.new(0,4); lay.Parent=f
    return f
end

local function SwitchTab(name)
    for n,t in pairs(tabs) do
        local active=(n==name)
        t.frame.Visible=active
        t.btn.BackgroundColor3=active and R.BG3 or R.Sidebar
        local col=active and R.Accent or R.TextDim
        t.ic.TextColor3=col; t.lbl.TextColor3=col
    end
    activeTab=name
    ContentFrame.CanvasPosition=Vector2.zero  -- scroll to top khi đổi tab
end

-- Separator trong sidebar
local function MakeSideSep(order)
    local sep=Instance.new("Frame"); sep.Size=UDim2.new(1,-8,0,1)
    sep.BackgroundColor3=R.Border; sep.BorderSizePixel=0
    sep.LayoutOrder=order; sep.Parent=Sidebar
end

-- Tab definitions
local tabDefs={
    {name="aimbot",   icon="⊕", label="Aimbot",   order=1},
    {name="visual",   icon="◉", label="Visual",   order=2},
    {name="misc",     icon="⚙", label="Misc",     order=4},
    {name="settings", icon="≡", label="Cài đặt",  order=5},
}
MakeSideSep(3)
for _,def in ipairs(tabDefs) do
    local frame=MakeTabFrame()
    local btn,ic,lbl=MakeSideBtn(def.icon,def.label,def.order)
    tabs[def.name]={frame=frame,btn=btn,ic=ic,lbl=lbl}
    btn.MouseButton1Click:Connect(function() SwitchTab(def.name) end)
end

-- ══════════════════════════════════════════════
--  UI Components
-- ══════════════════════════════════════════════

-- Header (tiêu đề mục)
local function MakeHeader(parent,text,order)
    local wrap=Instance.new("Frame"); wrap.Size=UDim2.new(1,0,0,20)
    wrap.BackgroundTransparency=1; wrap.LayoutOrder=order; wrap.ZIndex=22; wrap.Parent=parent
    local lbl=Instance.new("TextLabel"); lbl.Size=UDim2.new(1,-8,1,0); lbl.Position=UDim2.new(0,4,0,0)
    lbl.BackgroundTransparency=1; lbl.Text=text
    lbl.Font=Enum.Font.GothamBold; lbl.TextSize=10; lbl.TextColor3=R.Accent
    lbl.TextXAlignment=Enum.TextXAlignment.Left; lbl.ZIndex=23; lbl.Parent=wrap
    local line=Instance.new("Frame"); line.Size=UDim2.new(1,0,0,1); line.Position=UDim2.new(0,0,1,-1)
    line.BackgroundColor3=R.Border; line.BorderSizePixel=0; line.ZIndex=23; line.Parent=wrap
end

-- Row base
local function MakeRow(parent,order)
    local row=Instance.new("Frame"); row.Size=UDim2.new(1,0,0,28)
    row.BackgroundColor3=R.Row; row.BorderSizePixel=0
    row.LayoutOrder=order; row.ZIndex=23; row.Parent=parent
    Instance.new("UICorner",row).CornerRadius=UDim.new(0,4)
    local s=Instance.new("UIStroke"); s.Color=R.BorderLight; s.Thickness=0.5; s.Parent=row
    local pad=Instance.new("UIPadding"); pad.PaddingLeft=UDim.new(0,8); pad.PaddingRight=UDim.new(0,8)
    pad.PaddingTop=UDim.new(0,2); pad.PaddingBottom=UDim.new(0,2); pad.Parent=row
    return row
end

-- Label trong row — FIX: dùng UDim2.new scale thay vì width cứng
local function MakeRowLabel(parent,text)
    local lbl=Instance.new("TextLabel")
    lbl.Size=UDim2.new(0.6,0,1,0); lbl.Position=UDim2.new(0,0,0,0)
    lbl.BackgroundTransparency=1; lbl.Text=text
    lbl.Font=Enum.Font.Gotham; lbl.TextSize=11; lbl.TextColor3=R.Text
    lbl.TextXAlignment=Enum.TextXAlignment.Left
    lbl.TextTruncate=Enum.TextTruncate.None   -- FIX: hiện đủ tên
    lbl.ZIndex=24; lbl.Parent=parent; return lbl
end

-- Toggle
local function MakeToggle(parent,labelText,initVal,order,callback)
    local row=MakeRow(parent,order); MakeRowLabel(row,labelText)
    local sw=Instance.new("TextButton"); sw.Size=UDim2.new(0,36,0,18)
    sw.Position=UDim2.new(1,-36,0.5,-9)
    sw.Text=""; sw.AutoButtonColor=false; sw.BorderSizePixel=0
    sw.BackgroundColor3=initVal and R.Accent or R.Off; sw.ZIndex=25; sw.Parent=row
    Instance.new("UICorner",sw).CornerRadius=UDim.new(1,0)
    local knob=Instance.new("Frame"); knob.Size=UDim2.new(0,14,0,14)
    knob.Position=initVal and UDim2.new(1,-16,0.5,-7) or UDim2.new(0,2,0.5,-7)
    knob.BackgroundColor3=Color3.new(1,1,1); knob.BorderSizePixel=0; knob.ZIndex=26; knob.Parent=sw
    Instance.new("UICorner",knob).CornerRadius=UDim.new(1,0)
    local state=initVal
    sw.MouseButton1Click:Connect(function()
        state=not state
        sw.BackgroundColor3=state and R.Accent or R.Off
        knob.Position=state and UDim2.new(1,-16,0.5,-7) or UDim2.new(0,2,0.5,-7)
        if callback then callback(state) end
    end)
    return sw
end

-- Slider — dùng global connection (không tạo connection mới mỗi slider)
local _activeSlider=nil
UserInputService.InputEnded:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 then _activeSlider=nil end
end)
UserInputService.InputChanged:Connect(function(i)
    if _activeSlider and i.UserInputType==Enum.UserInputType.MouseMovement then
        local s=_activeSlider
        local abs=s.track.AbsolutePosition.X; local w2=s.track.AbsoluteSize.X
        local t2=math.clamp((i.Position.X-abs)/w2,0,1)
        local val=math.round(s.min+t2*(s.max-s.min))
        s.fill.Size=UDim2.new(t2,0,1,0); s.thumb.Position=UDim2.new(t2,-6,0.5,-6)
        s.valLbl.Text=tostring(val)..s.suffix
        if s.cb then s.cb(val) end
    end
end)

local function MakeSlider(parent,labelText,min,max,initVal,suffix,order,callback)
    local row=MakeRow(parent,order); MakeRowLabel(row,labelText)
    -- value label bên phải
    local valLbl=Instance.new("TextLabel"); valLbl.Size=UDim2.new(0,38,1,0)
    valLbl.Position=UDim2.new(1,-38,0,0); valLbl.BackgroundTransparency=1
    valLbl.Text=tostring(initVal)..suffix
    valLbl.Font=Enum.Font.GothamBold; valLbl.TextSize=10; valLbl.TextColor3=R.Accent
    valLbl.TextXAlignment=Enum.TextXAlignment.Right; valLbl.ZIndex=25; valLbl.Parent=row
    -- track
    local track=Instance.new("Frame"); track.Size=UDim2.new(0.35,0,0,4)
    track.Position=UDim2.new(0.6,0,0.5,-2)
    track.BackgroundColor3=R.BG3; track.BorderSizePixel=0; track.ZIndex=25; track.Parent=row
    Instance.new("UICorner",track).CornerRadius=UDim.new(1,0)
    local ratio=(initVal-min)/math.max(max-min,1)
    local fill=Instance.new("Frame"); fill.Size=UDim2.new(ratio,0,1,0)
    fill.BackgroundColor3=R.Accent; fill.BorderSizePixel=0; fill.ZIndex=26; fill.Parent=track
    Instance.new("UICorner",fill).CornerRadius=UDim.new(1,0)
    local thumb=Instance.new("TextButton"); thumb.Size=UDim2.new(0,13,0,13)
    thumb.Position=UDim2.new(ratio,-6,0.5,-6)
    thumb.BackgroundColor3=Color3.new(1,1,1); thumb.Text=""
    thumb.AutoButtonColor=false; thumb.BorderSizePixel=0; thumb.ZIndex=27; thumb.Parent=track
    Instance.new("UICorner",thumb).CornerRadius=UDim.new(1,0)
    local ts=Instance.new("UIStroke"); ts.Color=R.Accent; ts.Thickness=1.5; ts.Parent=thumb
    thumb.MouseButton1Down:Connect(function()
        _activeSlider={track=track,fill=fill,thumb=thumb,valLbl=valLbl,
            min=min,max=max,suffix=suffix,cb=callback}
    end)
end

-- Dropdown — FIX: có popup list thật, không chỉ cycle
local _openDropdown=nil  -- đóng dropdown cũ khi mở cái mới

local function MakeDropdown(parent,labelText,options,initIdx,order,callback)
    local row=MakeRow(parent,order); MakeRowLabel(row,labelText)
    -- selected button
    local selBtn=Instance.new("TextButton")
    selBtn.Size=UDim2.new(0.38,0,1,-4); selBtn.Position=UDim2.new(0.6,0,0,2)
    selBtn.BackgroundColor3=R.BG3; selBtn.Text=options[initIdx].." ▾"
    selBtn.Font=Enum.Font.Gotham; selBtn.TextSize=10; selBtn.TextColor3=R.Text
    selBtn.BorderSizePixel=0; selBtn.AutoButtonColor=false; selBtn.ZIndex=25; selBtn.Parent=row
    selBtn.TextTruncate=Enum.TextTruncate.AtEnd    -- FIX: cắt cuối nếu dài
    Instance.new("UICorner",selBtn).CornerRadius=UDim.new(0,3)
    local ss=Instance.new("UIStroke"); ss.Color=R.Border; ss.Thickness=0.5; ss.Parent=selBtn

    local idx=initIdx
    local dropPanel=nil
    local function closePanel()
        if dropPanel then dropPanel:Destroy(); dropPanel=nil end
        _openDropdown=nil
    end
    local function openPanel()
        if _openDropdown then _openDropdown() end  -- đóng cái cũ
        _openDropdown=closePanel
        -- tạo panel popup
        dropPanel=Instance.new("Frame")
        dropPanel.BackgroundColor3=R.DropBG; dropPanel.BorderSizePixel=0
        dropPanel.ZIndex=60; dropPanel.Parent=ScreenGui
        Instance.new("UICorner",dropPanel).CornerRadius=UDim.new(0,4)
        local dp=Instance.new("UIStroke"); dp.Color=R.Border; dp.Thickness=1; dp.Parent=dropPanel
        local lay=Instance.new("UIListLayout"); lay.SortOrder=Enum.SortOrder.LayoutOrder
        lay.Padding=UDim.new(0,1); lay.Parent=dropPanel
        -- tính vị trí tuyệt đối
        local function positionPanel()
            local abs=selBtn.AbsolutePosition; local sz=selBtn.AbsoluteSize
            local panelH=#options*22+4
            dropPanel.Position=UDim2.new(0,abs.X,0,abs.Y+sz.Y+2)
            dropPanel.Size=UDim2.new(0,sz.X,0,panelH)
        end
        positionPanel()
        -- các option item
        for i,opt in ipairs(options) do
            local item=Instance.new("TextButton")
            item.Size=UDim2.new(1,0,0,22); item.LayoutOrder=i
            item.BackgroundColor3= i==idx and R.BG3 or R.DropBG
            item.BackgroundTransparency= i==idx and 0 or 1
            item.Text=opt; item.Font=Enum.Font.Gotham; item.TextSize=10
            item.TextColor3= i==idx and R.Accent or R.Text
            item.BorderSizePixel=0; item.AutoButtonColor=false; item.ZIndex=61; item.Parent=dropPanel
            local lp2=Instance.new("UIPadding"); lp2.PaddingLeft=UDim.new(0,8); lp2.Parent=item
            item.MouseEnter:Connect(function()
                if i~=idx then item.BackgroundTransparency=0; item.BackgroundColor3=R.BG3 end
            end)
            item.MouseLeave:Connect(function()
                if i~=idx then item.BackgroundTransparency=1 end
            end)
            item.MouseButton1Click:Connect(function()
                idx=i; selBtn.Text=opt.." ▾"
                closePanel()
                if callback then callback(i,opt) end
            end)
        end
    end
    selBtn.MouseButton1Click:Connect(function()
        if dropPanel then closePanel() else openPanel() end
    end)
    -- đóng khi click ngoài
    UserInputService.InputBegan:Connect(function(inp)
        if inp.UserInputType==Enum.UserInputType.MouseButton1 and dropPanel then
            local ap=dropPanel.AbsolutePosition; local as=dropPanel.AbsoluteSize
            local mp=UserInputService:GetMouseLocation()
            if mp.X<ap.X or mp.X>ap.X+as.X or mp.Y<ap.Y or mp.Y>ap.Y+as.Y then
                closePanel()
            end
        end
    end)
end

-- ══════════════════════════════════════════════
--  Nội dung từng Tab
-- ══════════════════════════════════════════════

-- ─── AIMBOT ────────────────────────────────────
do
    local at=tabs["aimbot"].frame; local o=0; local function n() o=o+1; return o end
    MakeHeader(at,"BẬT / TẮT",n())
    MakeToggle(at,"Aimbot",CFG.AimbotEnabled,n(),function(v) CFG.AimbotEnabled=v end)
    MakeHeader(at,"PHẠM VI",n())
    MakeSlider(at,"FOV",10,180,CFG.AimbotFOV,"°",n(),function(v) CFG.AimbotFOV=v; UpdateFOVCircle() end)
    MakeSlider(at,"Tầm bắn (m)",0,1000,CFG.AimbotRange,"m",n(),function(v) CFG.AimbotRange=v end)
    MakeHeader(at,"ĐIỀU KIỆN",n())
    MakeDropdown(at,"Kích hoạt khi",{"Chỉ khi bắn","Giữ chuột phải","Tự động","Luôn luôn"},1,n(),function(i)
        CFG.AimbotCondition=({"OnShoot","RightHold","Auto","Always"})[i] end)
    MakeDropdown(at,"Chế độ nhắm",{"Gần tâm ngắm","Yếu nhất","Gần nhất","Xa nhất"},1,n(),function(i)
        CFG.AimbotMode=({"NearestCrosshair","Weakest","Nearest","Farthest"})[i] end)
    MakeDropdown(at,"Nhắm vào",{"Đầu","Thân","Chân","Tay"},1,n(),function(i)
        CFG.AimbotHitPart=({"Head","HumanoidRootPart","LeftFoot","LeftHand"})[i] end)
    MakeHeader(at,"PRO AIM",n())
    MakeToggle(at,"Hiện vòng FOV",CFG.ShowFOVCircle,n(),function(v) CFG.ShowFOVCircle=v; UpdateFOVCircle() end)
    MakeSlider(at,"Phản xạ (ms)",0,300,CFG.AimbotReactionMs,"ms",n(),function(v) CFG.AimbotReactionMs=v end)
    MakeSlider(at,"Overshoot",0,10,2,"",n(),function(v) CFG.AimbotOvershoot=v/10 end)
    MakeSlider(at,"Jitter",0,10,2,"",n(),function(v) CFG.AimbotJitter=v*0.6 end)
    MakeSlider(at,"Ease speed",1,10,3,"",n(),function(v) CFG.AimbotEaseIn=v/100; CFG.AimbotEaseOut=v/10*0.55 end)
end

-- ─── VISUAL ────────────────────────────────────
do
    local vt=tabs["visual"].frame; local o=0; local function n() o=o+1; return o end
    MakeHeader(vt,"BẬT / TẮT",n())
    MakeToggle(vt,"Visual ESP",CFG.VisualEnabled,n(),function(v) CFG.VisualEnabled=v end)
    MakeHeader(vt,"PHẠM VI",n())
    MakeSlider(vt,"Tầm ESP (m)",0,1000,CFG.ESPRange,"m",n(),function(v) CFG.ESPRange=v end)
    MakeHeader(vt,"CÁC LOẠI ESP",n())
    MakeToggle(vt,"Đường kẻ ESP",CFG.LineESP,n(),function(v) CFG.LineESP=v end)
    MakeToggle(vt,"Tên + khoảng cách",CFG.NameESP,n(),function(v) CFG.NameESP=v end)
    MakeToggle(vt,"Thanh máu",CFG.HealthESP,n(),function(v) CFG.HealthESP=v end)
    MakeToggle(vt,"Highlight (glow)",CFG.HighlightESP,n(),function(v) CFG.HighlightESP=v end)
    MakeHeader(vt,"MÀU SẮC",n())
    MakeDropdown(vt,"Màu enemy",{"Đỏ","Trắng","Vàng","Cam"},1,n(),function(i)
        CFG.ColEnemy=({Color3.fromRGB(255,68,68),Color3.new(1,1,1),Color3.fromRGB(255,220,0),Color3.fromRGB(255,140,0)})[i]
    end)
end

-- ─── MISC ──────────────────────────────────────
do
    local mt=tabs["misc"].frame; local o=0; local function n() o=o+1; return o end
    MakeHeader(mt,"FPS / ĐỒ HỌA",n())
    MakeToggle(mt,"FPS Boost",CFG.FPSBoost,n(),function(v) CFG.FPSBoost=v; ApplyGraphics() end)
    MakeDropdown(mt,"Mức đồ họa",{"Thấp nhất","Thấp","Trung bình","Cao","Tối đa"},1,n(),function(i)
        CFG.GraphicsQuality=i*2-1; if not CFG.FPSBoost then ApplyGraphics() end end)
    MakeHeader(mt,"CHUYỂN ĐỘNG",n())
    MakeToggle(mt,"Speed Hack",CFG.SpeedHack,n(),function(v) CFG.SpeedHack=v; ApplySpeed() end)
    MakeSlider(mt,"Hệ số tốc độ",10,50,10,"x",n(),function(v) CFG.SpeedFactor=v/10; ApplySpeed() end)
    MakeToggle(mt,"Nhảy vô hạn",CFG.InfJump,n(),function(v) CFG.InfJump=v; ApplySpeed() end)
    MakeToggle(mt,"No Clip",CFG.NoClip,n(),function(v) CFG.NoClip=v; ApplyNoClip() end)
end

-- ─── SETTINGS ──────────────────────────────────
do
    local st=tabs["settings"].frame; local o=0; local function n() o=o+1; return o end
    MakeHeader(st,"PHÍM TẮT",n())
    for _,kr in ipairs({
        {"Mở / đóng menu","Insert"},
        {"Bật/tắt Aimbot","F1"},
        {"Bật/tắt Visual","F2"},
        {"Bật/tắt FPS Boost","F3"},
    }) do
        local row=MakeRow(st,n()); MakeRowLabel(row,kr[1])
        local chip=Instance.new("TextLabel"); chip.Size=UDim2.new(0,52,1,-6)
        chip.Position=UDim2.new(1,-54,0,3)
        chip.BackgroundColor3=R.AccentDim; chip.Text=kr[2]
        chip.Font=Enum.Font.GothamBold; chip.TextSize=10
        chip.TextColor3=R.AccentHov; chip.BorderSizePixel=0; chip.ZIndex=25; chip.Parent=row
        Instance.new("UICorner",chip).CornerRadius=UDim.new(0,9)
    end
    MakeHeader(st,"THÔNG TIN",n())
    local ir=MakeRow(st,n()); MakeRowLabel(ir,"Phiên bản")
    local ver=Instance.new("TextLabel"); ver.Size=UDim2.new(0,90,1,0); ver.Position=UDim2.new(1,-90,0,0)
    ver.BackgroundTransparency=1; ver.Text="v6.0 (UI fixed)"
    ver.Font=Enum.Font.Gotham; ver.TextSize=10; ver.TextColor3=R.TextDim
    ver.TextXAlignment=Enum.TextXAlignment.Right; ver.ZIndex=25; ver.Parent=ir
    local er=MakeRow(st,n()); MakeRowLabel(er,"Executor")
    local einfo=Instance.new("TextLabel"); einfo.Size=UDim2.new(0,90,1,0); einfo.Position=UDim2.new(1,-90,0,0)
    einfo.BackgroundTransparency=1; einfo.Text=identifyexecutor and identifyexecutor() or "?"
    einfo.Font=Enum.Font.Gotham; einfo.TextSize=10; einfo.TextColor3=R.TextDim
    einfo.TextXAlignment=Enum.TextXAlignment.Right; einfo.ZIndex=25; einfo.Parent=er
end

-- ══════════════════════════════════════════════
--  Menu toggle + drag
-- ══════════════════════════════════════════════
local menuOpen=false
local function ToggleMenu(open)
    menuOpen=open; MenuFrame.Visible=open
    if open and not activeTab then SwitchTab("aimbot") end
end

OrbBtn.MouseButton1Click:Connect(function() ToggleMenu(not menuOpen) end)
CloseBtn.MouseButton1Click:Connect(function() ToggleMenu(false) end)
MinBtn.MouseButton1Click:Connect(function()
    ContentFrame.Visible=not ContentFrame.Visible
    StatusBar.Visible=ContentFrame.Visible; Sidebar.Visible=ContentFrame.Visible
end)

-- Drag (TitleBar)
local dragging,dragStart,startPos=false,nil,nil
TitleBar.InputBegan:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 then
        dragging=true; dragStart=i.Position; startPos=MenuFrame.Position
    end
end)
TitleBar.InputEnded:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 then dragging=false end
end)
UserInputService.InputChanged:Connect(function(i)
    if dragging and i.UserInputType==Enum.UserInputType.MouseMovement then
        local d=i.Position-dragStart
        MenuFrame.Position=UDim2.new(
            startPos.X.Scale, startPos.X.Offset+d.X,
            startPos.Y.Scale, startPos.Y.Offset+d.Y)
    end
end)

-- Hotkeys
UserInputService.InputBegan:Connect(function(i,gp)
    if gp then return end
    if     i.KeyCode==Enum.KeyCode.Insert then ToggleMenu(not menuOpen)
    elseif i.KeyCode==Enum.KeyCode.F1     then CFG.AimbotEnabled=not CFG.AimbotEnabled
    elseif i.KeyCode==Enum.KeyCode.F2     then CFG.VisualEnabled=not CFG.VisualEnabled
    elseif i.KeyCode==Enum.KeyCode.F3     then CFG.FPSBoost=not CFG.FPSBoost; ApplyGraphics()
    end
end)

-- ── Init ───────────────────────────────────────
SwitchTab("aimbot")
ToggleMenu(true)
UpdateFOVCircle()
dbg("FINAL","UI sẵn sàng  |  Parent="..tostring(ScreenGui.Parent and ScreenGui.Parent:GetFullName() or "NIL"))

-- ══════════════════════════════════════════════
--  RenderStepped — ESP + FPS display
-- ══════════════════════════════════════════════
RunService.RenderStepped:Connect(function()
    Camera = workspace.CurrentCamera or Camera
    -- FPS display
    FpsLabel.Text = string.format("%.0f fps", fpsValue)
    FpsLabel.TextColor3 =
        fpsValue>80 and Color3.fromRGB(80,220,80) or
        fpsValue>50 and Color3.fromRGB(220,200,60) or Color3.fromRGB(220,80,80)
    StatusText.Text = "FPS: "..fpsValue.."  |  Rivals  |  ✓ OK"
    -- Aimbot
    ProAimStep()
    -- ESP — thoát sớm nếu tắt
    if not CFG.VisualEnabled then
        for p in pairs(pool) do HideESP(p); HideLine(p) end
        return
    end
    local localChar=lp.Character; local localRoot=localChar and GetRoot(localChar)
    local lineTop=Vector2.new(Camera.ViewportSize.X/2, 0)
    for _,player in ipairs(Players:GetPlayers()) do
        if player~=lp then
            local char=player.Character; local root=char and GetRoot(char); local hum=char and GetHum(char)
            if not char or not root or not hum or hum.Health<=0 then
                HideESP(player); HideLine(player)
            else
                local dist = localRoot and (root.Position-localRoot.Position).Magnitude or math.huge
                if dist>CFG.ESPRange then
                    HideESP(player); HideLine(player)
                else
                    local sp,inView=W2S(root.Position)
                    if not inView then HideESP(player); HideLine(player)
                    else
                        AttachESP(player); local t=pool[player]
                        t.billboard.Enabled=CFG.NameESP
                        if CFG.NameESP then
                            t.nameLbl.Text=player.DisplayName
                            t.distLbl.Text="["..math.floor(dist).."m]"
                        end
                        t.highlight.Enabled=CFG.HighlightESP
                        t.highlight.FillColor=CFG.ColEnemy
                        DrawLine(player,lineTop,sp)
                    end
                end
            end
        end
    end
    for p in pairs(pool) do if not p.Parent then CleanESP(p); CleanLine(p) end end
end)

Players.PlayerRemoving:Connect(function(p) CleanESP(p); CleanLine(p) end)
