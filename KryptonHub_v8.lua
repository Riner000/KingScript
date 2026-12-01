--[[
╔══════════════════════════════════════════════════════╗
║          KRYPTON HUB v8  —  RIVALS EDITION           ║
║  Viết lại hoàn toàn từ research các script thực tế   ║
║  Fix: aim giật, esp box, line, healthbar, drag menu  ║
╚══════════════════════════════════════════════════════╝
  Kỹ thuật aimbot: exponential decay (không giật)
  ESP: GetBoundingBox() 8 corners (chuẩn xác)
  Drawing: Frame-based với ma trận đúng
  Drag: InputObject.Position delta (không bị block)
--]]

-- ═══════════════════════════════════════════
-- §0  EXECUTOR ENV
-- ═══════════════════════════════════════════
local GE = (getgenv and getgenv()) or (getrenv and getrenv()) or _G
local function ep(n) return rawget(GE,n) end

local writefile        = writefile        or ep("writefile")
local gethui           = gethui           or ep("gethui")
local syn              = syn              or ep("syn")
local mousemoverel     = mousemoverel     or ep("mousemoverel")
local mouse1press      = mouse1press      or ep("mouse1press")
local mouse1release    = mouse1release    or ep("mouse1release")
local mouse1click      = mouse1click      or ep("mouse1click")
local identifyexecutor = identifyexecutor or ep("identifyexecutor")

-- ═══════════════════════════════════════════
-- §1  SERVICES & GLOBALS
-- ═══════════════════════════════════════════
if not game:IsLoaded() then game.Loaded:Wait() end
local Players  = game:GetService("Players")
local RS       = game:GetService("RunService")
local UIS      = game:GetService("UserInputService")
local CoreGui  = game:GetService("CoreGui")

local lp = Players.LocalPlayer
if not lp then Players:GetPropertyChangedSignal("LocalPlayer"):Wait(); lp = Players.LocalPlayer end
local lpgui; pcall(function() lpgui = lp:WaitForChild("PlayerGui",15) end)
local Cam = workspace.CurrentCamera

-- ═══════════════════════════════════════════
-- §2  CFG
-- ═══════════════════════════════════════════
local CFG = {
    -- Aimbot
    AimOn         = false,
    AimFOV        = 150,         -- pixel radius
    AimRange      = 600,         -- studs
    AimPart       = "Head",      -- Head / HumanoidRootPart / UpperTorso
    AimTarget     = "FOV",       -- FOV (gần tâm) / Closest / LowHP
    AimKey        = "MB2",       -- MB2=chuột phải / MB1=trái / Always
    -- Smooth: hằng số decay. Nhỏ = nhanh & giật. Lớn = chậm & mượt.
    -- Công thức đúng: factor = 1 - SMOOTH/(dt + SMOOTH)
    -- SMOOTH=0.05 rất nhanh, 0.12 cân bằng, 0.25 chậm mượt
    AimSmooth     = 0.10,
    AimPredMs     = 70,          -- ms predict lead shot
    AimAutoFire   = false,       -- tự bắn khi aim vào target
    AimFirePx     = 8,           -- pixel từ tâm để fire
    ShowFOV       = true,
_sliderActive=nil  -- global slider state
    -- ESP
    ESPOn         = true,
    ESPRange      = 700,
    BoxESP        = true,
    NameESP       = true,
    DistESP       = true,
    HealthESP     = true,
    LineESP       = true,
    HighlightESP  = false,
    ESPColor      = Color3.fromRGB(255,55,55),
    -- Misc
    SpeedOn       = false,
    SpeedX        = 1.6,
    InfJump       = false,
    NoClip        = false,
    FPSBoost      = false,
}

-- ═══════════════════════════════════════════
-- §3  THEME
-- ═══════════════════════════════════════════
local C = {
    BG    = Color3.fromRGB(11,7,7),
    BG2   = Color3.fromRGB(19,12,12),
    BG3   = Color3.fromRGB(28,16,16),
    Side  = Color3.fromRGB(15,9,9),
    Title = Color3.fromRGB(17,10,10),
    Row   = Color3.fromRGB(24,13,13),
    Acc   = Color3.fromRGB(220,32,32),
    AccH  = Color3.fromRGB(255,62,62),
    AccD  = Color3.fromRGB(90,10,10),
    Brd   = Color3.fromRGB(60,18,18),
    BrdL  = Color3.fromRGB(44,14,14),
    Txt   = Color3.fromRGB(230,218,218),
    TxtD  = Color3.fromRGB(150,130,130),
    Off   = Color3.fromRGB(48,30,30),
    Drop  = Color3.fromRGB(16,9,9),
}

-- ═══════════════════════════════════════════
-- §4  UTIL
-- ═══════════════════════════════════════════
local function w2s(pos)
    local v,ok = Cam:WorldToViewportPoint(pos)
    return Vector2.new(v.X,v.Y), v.Z>0, v.Z
end
local function root(c) return c and c:FindFirstChild("HumanoidRootPart") end
local function hum(c)  return c and c:FindFirstChildOfClass("Humanoid") end
local function alive(p)
    local ch=p.Character; local h=hum(ch)
    return ch and h and h.Health>0
end
local function scr() local v=Cam.ViewportSize; return Vector2.new(v.X/2,v.Y/2) end
local function vel(ch)
    local r=root(ch); if r then return r.AssemblyLinearVelocity end; return Vector3.zero
end

-- ─── BoundingBox 2D (chuẩn, dùng GetBoundingBox) ───
-- Trả về minX,minY,maxX,maxY (screen space) hoặc nil nếu không visible
local function getBBox2D(char)
    local ok,cf,sz = pcall(function() return char:GetBoundingBox() end)
    if not ok or not cf then return nil end
    local h2=sz/2
    -- 8 góc của AABB trong world space
    local corners={
        Vector3.new( h2.X, h2.Y, h2.Z),
        Vector3.new(-h2.X, h2.Y, h2.Z),
        Vector3.new( h2.X,-h2.Y, h2.Z),
        Vector3.new(-h2.X,-h2.Y, h2.Z),
        Vector3.new( h2.X, h2.Y,-h2.Z),
        Vector3.new(-h2.X, h2.Y,-h2.Z),
        Vector3.new( h2.X,-h2.Y,-h2.Z),
        Vector3.new(-h2.X,-h2.Y,-h2.Z),
    }
    local mnX,mnY,mxX,mxY = math.huge,math.huge,-math.huge,-math.huge
    for _,c in ipairs(corners) do
        local world=cf:PointToWorldSpace(c)
        local sp,onScreen=w2s(world)
        if not onScreen then return nil end
        if sp.X<mnX then mnX=sp.X end; if sp.Y<mnY then mnY=sp.Y end
        if sp.X>mxX then mxX=sp.X end; if sp.Y>mxY then mxY=sp.Y end
    end
    if mxX<=mnX or mxY<=mnY then return nil end
    return mnX,mnY,mxX,mxY
end

-- ═══════════════════════════════════════════
-- §5  SCREENGUI
-- ═══════════════════════════════════════════
do
    local function del(parent)
        if not parent then return end
        local o=parent:FindFirstChild("KryptonHub")
        if o then o:Destroy() end
    end
    del(CoreGui); del(gethui and gethui()); del(lpgui)
end
local SG=Instance.new("ScreenGui")
SG.Name="KryptonHub"; SG.ResetOnSpawn=false
SG.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
SG.IgnoreGuiInset=true; SG.DisplayOrder=999
local function attachSG()
    if pcall(function()SG.Parent=CoreGui end) and SG.Parent then return end
    if gethui and pcall(function()SG.Parent=gethui()end) and SG.Parent then return end
    if syn and syn.protect_gui then
        if pcall(function()syn.protect_gui(SG);SG.Parent=CoreGui end) and SG.Parent then return end
    end
    pcall(function()SG.Parent=lpgui end)
end
attachSG()

-- ═══════════════════════════════════════════
-- §6  ESP DRAWING (Frame-based)
-- ═══════════════════════════════════════════
-- Layer không ăn input
local Layer=Instance.new("Frame")
Layer.Size=UDim2.new(1,0,1,0); Layer.BackgroundTransparency=1
Layer.BorderSizePixel=0; Layer.ZIndex=1; Layer.Active=false; Layer.Parent=SG

-- ─── Frame line helper ───────────────────────────────
-- Vẽ 1 đường thẳng từ p1 đến p2 bằng Frame xoay
-- thick: độ dày pixel
local function mkLine(parent)
    local f=Instance.new("Frame")
    f.AnchorPoint=Vector2.new(0,0.5)
    f.BackgroundColor3=C.Acc; f.BorderSizePixel=0
    f.ZIndex=2; f.Active=false; f.Parent=parent
    f.Visible=false; return f
end
local function setLine(f,p1,p2,col,thick)
    local dx=p2.X-p1.X; local dy=p2.Y-p1.Y
    local len=math.sqrt(dx*dx+dy*dy)
    if len<0.5 then f.Visible=false; return end
    f.Position=UDim2.new(0,p1.X,0,p1.Y)
    f.Size=UDim2.new(0,len,0,thick or 1)
    f.Rotation=math.deg(math.atan2(dy,dx))
    f.BackgroundColor3=col or C.Acc
    f.Visible=true
end

-- ─── Box (4 đường) ───────────────────────────────────
local function mkBox(parent)
    local b={}
    for _=1,4 do b[#b+1]=mkLine(parent) end   -- T,B,L,R
    return b
end
local function setBox(b,x0,y0,x1,y1,col,thick)
    -- Top, Bottom
    setLine(b[1],Vector2.new(x0,y0),Vector2.new(x1,y0),col,thick)
    setLine(b[2],Vector2.new(x0,y1),Vector2.new(x1,y1),col,thick)
    -- Left, Right
    setLine(b[3],Vector2.new(x0,y0),Vector2.new(x0,y1),col,thick)
    setLine(b[4],Vector2.new(x1,y0),Vector2.new(x1,y1),col,thick)
end
local function hideBox(b) for _,l in ipairs(b) do l.Visible=false end end

-- ─── Health bar (vertical) ───────────────────────────
local function mkHealthBar(parent)
    local bg=Instance.new("Frame")
    bg.BackgroundColor3=Color3.new(0,0,0)
    bg.BackgroundTransparency=0.5; bg.BorderSizePixel=0
    bg.ZIndex=3; bg.Active=false; bg.Visible=false; bg.Parent=parent
    local fg=Instance.new("Frame")
    fg.BackgroundColor3=Color3.fromRGB(80,255,80)
    fg.BorderSizePixel=0; fg.ZIndex=4; fg.Active=false; fg.Parent=bg
    return bg,fg
end
local function setHealthBar(bg,fg,x0,y0,x1,y1,pct)
    local W=3; local H=math.max(y1-y0,4)
    local hpH=math.floor(H*math.clamp(pct,0,1))
    bg.Position=UDim2.new(0,x0-W-2,0,y0); bg.Size=UDim2.new(0,W,0,H); bg.Visible=true
    fg.Size=UDim2.new(1,0,0,hpH); fg.Position=UDim2.new(0,0,1,-hpH)
    local col= pct>0.6 and Color3.fromRGB(80,255,80)
            or pct>0.3 and Color3.fromRGB(255,220,0)
            or Color3.fromRGB(255,60,60)
    fg.BackgroundColor3=col
end

-- ─── Billboard (name + dist) ─────────────────────────
local function mkBillboard(player)
    local bb=Instance.new("BillboardGui")
    bb.Name="KBB_"..player.Name; bb.AlwaysOnTop=true
    bb.Size=UDim2.new(0,120,0,36); bb.StudsOffset=Vector3.new(0,3.5,0)
    bb.ResetOnSpawn=false; bb.Enabled=false
    local n=Instance.new("TextLabel")
    n.Size=UDim2.new(1,0,0.55,0); n.BackgroundTransparency=1
    n.Font=Enum.Font.GothamBold; n.TextSize=13; n.TextColor3=Color3.new(1,1,1)
    n.TextStrokeTransparency=0.2; n.TextStrokeColor3=Color3.new(0,0,0)
    n.TextXAlignment=Enum.TextXAlignment.Center; n.Parent=bb
    local d=Instance.new("TextLabel")
    d.Size=UDim2.new(1,0,0.45,0); d.Position=UDim2.new(0,0,0.55,0)
    d.BackgroundTransparency=1; d.Font=Enum.Font.Gotham; d.TextSize=11
    d.TextColor3=Color3.fromRGB(220,185,185)
    d.TextStrokeTransparency=0.25; d.TextStrokeColor3=Color3.new(0,0,0)
    d.TextXAlignment=Enum.TextXAlignment.Center; d.Parent=bb
    return bb,n,d
end

-- ─── Highlight ───────────────────────────────────────
local function mkHighlight()
    local h=Instance.new("Highlight")
    h.FillColor=CFG.ESPColor; h.OutlineColor=CFG.ESPColor
    h.FillTransparency=0.55; h.OutlineTransparency=0; h.Enabled=false
    return h
end

-- ─── Pool ────────────────────────────────────────────
local pool={} -- [player]={box,hbg,hfg,tracer,bb,namL,dstL,hl}

local function getEntry(player)
    if pool[player] then return pool[player] end
    local e={}
    e.box   = mkBox(Layer)
    e.hbg,e.hfg = mkHealthBar(Layer)
    e.tracer= mkLine(Layer)
    e.bb,e.namL,e.dstL = mkBillboard(player)
    e.hl    = mkHighlight()
    pool[player]=e; return e
end

local function hideEntry(player)
    local e=pool[player]; if not e then return end
    hideBox(e.box); e.hbg.Visible=false; e.tracer.Visible=false
    if e.bb  then e.bb.Enabled=false end
    if e.hl  then e.hl.Enabled=false end
end

local function cleanEntry(player)
    local e=pool[player]; if not e then return end
    for _,l in ipairs(e.box) do l:Destroy() end
    e.hbg:Destroy(); e.tracer:Destroy()
    if e.bb  and e.bb.Parent  then e.bb:Destroy() end
    if e.hl  and e.hl.Parent  then e.hl:Destroy() end
    pool[player]=nil
end

local function attachEntry(player,e)
    local ch=player.Character; if not ch then return end
    local head=ch:FindFirstChild("Head") or root(ch)
    if head and e.bb.Parent~=head then e.bb.Parent=head end
    e.hl.Adornee=ch
    if e.hl.Parent~=ch then e.hl.Parent=ch end
end

-- ═══════════════════════════════════════════
-- §7  FOV CIRCLE
-- ═══════════════════════════════════════════
local FovF=Instance.new("Frame")
FovF.AnchorPoint=Vector2.new(0.5,0.5); FovF.BackgroundTransparency=1
FovF.BorderSizePixel=0; FovF.ZIndex=5; FovF.Active=false; FovF.Parent=SG
Instance.new("UICorner",FovF).CornerRadius=UDim.new(1,0)
local FovS=Instance.new("UIStroke"); FovS.Color=C.Acc; FovS.Thickness=1.5; FovS.Parent=FovF
local function refreshFov()
    local px=CFG.AimFOV*2
    FovF.Size=UDim2.new(0,px,0,px); FovF.Position=UDim2.new(0.5,0,0.5,0)
    FovF.Visible=CFG.ShowFOV and CFG.AimOn
end

-- ═══════════════════════════════════════════
-- §8  AIMBOT — exponential decay (không giật)
-- ═══════════════════════════════════════════
-- Công thức đúng từ Roblox DevForum:
--   alpha = 1 - SMOOTH / (dt + SMOOTH)
-- Khi dt nhỏ (high FPS) alpha nhỏ → di chuyển ít → không giật
-- SMOOTH=0.08: nhanh sắc bén, 0.15: mượt tự nhiên, 0.25: chậm

local AIM={target=nil,firing=false}

local function aimPart(ch)
    -- R15: Head, UpperTorso; R6: Head, Torso
    return ch:FindFirstChild(CFG.AimPart)
        or ch:FindFirstChild("Head")
        or ch:FindFirstChild("UpperTorso")
        or ch:FindFirstChild("Torso")
        or root(ch)
end

local function shouldAim()
    if CFG.AimKey=="Always" then return true end
    if CFG.AimKey=="MB2"    then return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) end
    if CFG.AimKey=="MB1"    then return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) end
    return false
end

local function selectTarget()
    local best,bestScore=nil,math.huge
    local cPos=Cam.CFrame.Position
    for _,p in ipairs(Players:GetPlayers()) do
        if p~=lp and alive(p) then
            local ch=p.Character
            local part=aimPart(ch)
            if part then
                -- predict
                local predictPos=part.Position + vel(ch)*(CFG.AimPredMs/1000)
                local sp,onScr=w2s(predictPos)
                if onScr then
                    local dist=(part.Position-cPos).Magnitude
                    if dist<=CFG.AimRange then
                        local fovDist=(sp-scr()).Magnitude
                        if fovDist<=CFG.AimFOV then
                            local score=
                                CFG.AimTarget=="FOV"     and fovDist or
                                CFG.AimTarget=="LowHP"   and (hum(ch) and hum(ch).Health or math.huge) or
                                dist   -- Closest
                            if score<bestScore then bestScore=score; best=p end
                        end
                    end
                end
            end
        end
    end
    return best
end

local function aimStep(dt)
    if not CFG.AimOn or not shouldAim() then
        AIM.target=nil; AIM.firing=false; return
    end
    local tgt=selectTarget()
    AIM.target=tgt
    if not tgt then AIM.firing=false; return end

    local ch=tgt.Character; if not ch then return end
    local part=aimPart(ch);  if not part then return end

    local predictPos=part.Position + vel(ch)*(CFG.AimPredMs/1000)
    local sp,onScr=w2s(predictPos)
    if not onScr then AIM.target=nil; return end

    local ctr=scr()
    local delta=sp-ctr
    local distPx=delta.Magnitude
    if distPx<0.5 then AIM.firing=false; return end

    -- *** Exponential decay — KHÔNG GIẬT ***
    -- alpha tỷ lệ thuận dt: frame nhanh → alpha nhỏ → move ít → smooth
    local alpha = 1 - CFG.AimSmooth / (dt + CFG.AimSmooth)
    alpha = math.clamp(alpha, 0, 1)

    local moveX = delta.X * alpha
    local moveY = delta.Y * alpha

    -- cap để không tele
    local cap = math.min(distPx * 0.6, 60)
    local mag = math.sqrt(moveX*moveX + moveY*moveY)
    if mag > cap then local s=cap/mag; moveX=moveX*s; moveY=moveY*s end

    if mousemoverel and mag>0.3 then
        mousemoverel(moveX, moveY)
    end

    -- Auto fire
    if CFG.AimAutoFire and distPx < CFG.AimFirePx then
        if not AIM.firing then
            AIM.firing=true
            if mouse1press then
                mouse1press()
                task.delay(0.06,function()
                    if mouse1release then mouse1release() end
                    task.wait(0.05); AIM.firing=false
                end)
            elseif mouse1click then
                mouse1click(); AIM.firing=false
            end
        end
    else
        AIM.firing=false
    end
end

-- ═══════════════════════════════════════════
-- §9  MISC
-- ═══════════════════════════════════════════
local ugs; pcall(function() ugs=UserSettings():GetService("UserGameSettings") end)
local function applyGfx()
    if not ugs then return end
    pcall(function()
        ugs.SavedQualityLevel=CFG.FPSBoost
            and Enum.SavedQualitySetting.QualityLevel1
            or Enum.SavedQualitySetting.Automatic
    end)
end
local BASE_WS,BASE_JP=16,50
local noClipConn
local function applySpeed()
    local ch=lp.Character; local h=hum(ch); if not h then return end
    h.WalkSpeed = CFG.SpeedOn and BASE_WS*CFG.SpeedX or BASE_WS
    h.JumpPower = CFG.InfJump and 999 or BASE_JP
end
local function applyNoClip()
    if noClipConn then noClipConn:Disconnect(); noClipConn=nil end
    if not CFG.NoClip then
        local ch=lp.Character; if not ch then return end
        for _,p in ipairs(ch:GetDescendants()) do
            if p:IsA("BasePart") then p.CanCollide=true end
        end; return
    end
    noClipConn=RS.Stepped:Connect(function()
        local ch=lp.Character; if not ch then return end
        for _,p in ipairs(ch:GetDescendants()) do
            if p:IsA("BasePart") then p.CanCollide=false end
        end
    end)
end
lp.CharacterAdded:Connect(function() task.wait(0.6); applySpeed(); applyNoClip() end)

-- ═══════════════════════════════════════════
-- §10  UI BUILD
-- ═══════════════════════════════════════════

-- ─── Orb ─────────────────────────────────────────────
local OrbF=Instance.new("Frame")
OrbF.Size=UDim2.new(0,138,0,44); OrbF.Position=UDim2.new(0,14,0,14)
OrbF.BackgroundColor3=C.BG; OrbF.BackgroundTransparency=0.05
OrbF.BorderSizePixel=0; OrbF.ZIndex=100; OrbF.Parent=SG
Instance.new("UICorner",OrbF).CornerRadius=UDim.new(1,0)
local OStr=Instance.new("UIStroke"); OStr.Color=C.Acc; OStr.Thickness=1.3
OStr.Transparency=0.3; OStr.Parent=OrbF

local LogF=Instance.new("Frame")
LogF.Size=UDim2.new(0,44,0,44); LogF.BackgroundColor3=C.Acc
LogF.BorderSizePixel=0; LogF.ClipsDescendants=true; LogF.ZIndex=101; LogF.Parent=OrbF
Instance.new("UICorner",LogF).CornerRadius=UDim.new(1,0)
local grad=Instance.new("UIGradient")
grad.Color=ColorSequence.new{ColorSequenceKeypoint.new(0,Color3.fromRGB(255,65,65)),
    ColorSequenceKeypoint.new(1,Color3.fromRGB(135,8,8))}
grad.Rotation=135; grad.Parent=LogF
local KTxt=Instance.new("TextLabel")
KTxt.Size=UDim2.new(1,0,1,0); KTxt.BackgroundTransparency=1; KTxt.Text="K"
KTxt.Font=Enum.Font.GothamBold; KTxt.TextSize=22
KTxt.TextColor3=Color3.fromRGB(255,215,215)
KTxt.TextXAlignment=Enum.TextXAlignment.Center; KTxt.TextYAlignment=Enum.TextYAlignment.Center
KTxt.ZIndex=102; KTxt.Parent=LogF

local FpsL=Instance.new("TextLabel")
FpsL.Size=UDim2.new(1,-52,0,20); FpsL.Position=UDim2.new(0,50,0,5)
FpsL.BackgroundTransparency=1; FpsL.Text="60 fps"
FpsL.Font=Enum.Font.GothamBold; FpsL.TextSize=14
FpsL.TextColor3=Color3.fromRGB(80,220,80)
FpsL.TextXAlignment=Enum.TextXAlignment.Left; FpsL.ZIndex=101; FpsL.Parent=OrbF

local SubL=Instance.new("TextLabel")
SubL.Size=UDim2.new(1,-52,0,14); SubL.Position=UDim2.new(0,50,0,24)
SubL.BackgroundTransparency=1; SubL.Text="Krypton · Rivals"
SubL.Font=Enum.Font.Gotham; SubL.TextSize=10; SubL.TextColor3=C.TxtD
SubL.TextXAlignment=Enum.TextXAlignment.Left; SubL.ZIndex=101; SubL.Parent=OrbF

local OrbBtn=Instance.new("TextButton")
OrbBtn.Size=UDim2.new(1,0,1,0); OrbBtn.BackgroundTransparency=1
OrbBtn.Text=""; OrbBtn.ZIndex=110; OrbBtn.Parent=OrbF

-- Orb drag
local oDrag=false; local oDS,oSP
OrbBtn.InputBegan:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 then
        oDrag=true; oDS=i.Position; oSP=OrbF.Position
    end
end)
UIS.InputEnded:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 then oDrag=false end
end)

-- ─── Menu Frame ──────────────────────────────────────
local MenuF=Instance.new("Frame")
MenuF.Size=UDim2.new(0,370,0,490); MenuF.Position=UDim2.new(0,14,0,66)
MenuF.BackgroundColor3=C.BG; MenuF.BorderSizePixel=0
MenuF.Visible=false; MenuF.ZIndex=50; MenuF.Parent=SG
Instance.new("UICorner",MenuF).CornerRadius=UDim.new(0,8)
local MStr=Instance.new("UIStroke"); MStr.Color=C.Brd; MStr.Thickness=1; MStr.Parent=MenuF

local Shad=Instance.new("Frame")
Shad.Size=UDim2.new(1,14,1,14); Shad.Position=UDim2.new(0,-7,0,7)
Shad.BackgroundColor3=Color3.new(0,0,0); Shad.BackgroundTransparency=0.62
Shad.BorderSizePixel=0; Shad.ZIndex=49; Shad.Active=false; Shad.Parent=MenuF
Instance.new("UICorner",Shad).CornerRadius=UDim.new(0,10)

-- TitleBar
local TBar=Instance.new("Frame")
TBar.Size=UDim2.new(1,0,0,32); TBar.BackgroundColor3=C.Title
TBar.BorderSizePixel=0; TBar.ZIndex=51; TBar.Parent=MenuF
Instance.new("UICorner",TBar).CornerRadius=UDim.new(0,8)
local TFill=Instance.new("Frame")
TFill.Size=UDim2.new(1,0,0.5,0); TFill.Position=UDim2.new(0,0,0.5,0)
TFill.BackgroundColor3=C.Title; TFill.BorderSizePixel=0; TFill.ZIndex=51; TFill.Parent=TBar
local TLine=Instance.new("Frame"); TLine.Size=UDim2.new(1,0,0,1); TLine.Position=UDim2.new(0,0,1,-1)
TLine.BackgroundColor3=C.Brd; TLine.BorderSizePixel=0; TLine.ZIndex=52; TLine.Parent=TBar
local TTxt=Instance.new("TextLabel")
TTxt.Size=UDim2.new(1,-110,1,0); TTxt.Position=UDim2.new(0,12,0,0)
TTxt.BackgroundTransparency=1; TTxt.Text="✦ Krypton Hub  ·  Rivals"
TTxt.Font=Enum.Font.GothamBold; TTxt.TextSize=12; TTxt.TextColor3=C.Txt
TTxt.TextXAlignment=Enum.TextXAlignment.Left; TTxt.ZIndex=52; TTxt.Parent=TBar

local function mkWBtn(icon,rx,hcol)
    local b=Instance.new("TextButton")
    b.Size=UDim2.new(0,30,1,-6); b.Position=UDim2.new(1,rx,0,3)
    b.BackgroundTransparency=1; b.Text=icon; b.Font=Enum.Font.GothamBold
    b.TextSize=11; b.TextColor3=C.TxtD; b.AutoButtonColor=false; b.ZIndex=53; b.Parent=TBar
    Instance.new("UICorner",b).CornerRadius=UDim.new(0,4)
    b.MouseEnter:Connect(function() b.BackgroundTransparency=0; b.BackgroundColor3=hcol end)
    b.MouseLeave:Connect(function() b.BackgroundTransparency=1 end)
    return b
end
local MinBtn   = mkWBtn("─",-68,C.BG3)
local CloseBtn = mkWBtn("✕",-36,Color3.fromRGB(160,20,20))
CloseBtn.MouseEnter:Connect(function() CloseBtn.TextColor3=Color3.new(1,1,1) end)
CloseBtn.MouseLeave:Connect(function() CloseBtn.TextColor3=C.TxtD end)

-- DRAG MENU — dùng UIS.InputChanged toàn cục
-- TBar bắt đầu drag, UIS.InputChanged xử lý movement, UIS.InputEnded kết thúc
local mDrag=false; local mDS,mSP
TBar.InputBegan:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 then
        mDrag=true; mDS=i.Position; mSP=MenuF.Position
    end
end)
-- InputEnded dùng chung với orb (đã khai báo bên trên)

-- UIS.InputChanged — xử lý cả orb drag và menu drag
UIS.InputChanged:Connect(function(i)
    if i.UserInputType~=Enum.UserInputType.MouseMovement then return end
    if oDrag and oDS then
        local d=i.Position-oDS
        OrbF.Position=UDim2.new(oSP.X.Scale,oSP.X.Offset+d.X,oSP.Y.Scale,oSP.Y.Offset+d.Y)
    end
    if mDrag and mDS then
        local d=i.Position-mDS
        MenuF.Position=UDim2.new(mSP.X.Scale,mSP.X.Offset+d.X,mSP.Y.Scale,mSP.Y.Offset+d.Y)
    end
    -- slider handled in §13
end)
UIS.InputEnded:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 then
        oDrag=false; mDrag=false; _sliderActive=nil
    end
end)

-- Sidebar
local SideF=Instance.new("Frame")
SideF.Size=UDim2.new(0,106,1,-54); SideF.Position=UDim2.new(0,0,0,32)
SideF.BackgroundColor3=C.Side; SideF.BorderSizePixel=0; SideF.ZIndex=51; SideF.Parent=MenuF
local SL=Instance.new("Frame"); SL.Size=UDim2.new(0,1,1,0); SL.Position=UDim2.new(1,-1,0,0)
SL.BackgroundColor3=C.Brd; SL.BorderSizePixel=0; SL.ZIndex=52; SL.Parent=SideF
local SLay=Instance.new("UIListLayout"); SLay.SortOrder=Enum.SortOrder.LayoutOrder; SLay.Parent=SideF
local SPad=Instance.new("UIPadding")
SPad.PaddingTop=UDim.new(0,6); SPad.PaddingLeft=UDim.new(0,4); SPad.PaddingRight=UDim.new(0,4); SPad.Parent=SideF

-- Content
local Content=Instance.new("ScrollingFrame")
Content.Size=UDim2.new(1,-106,1,-54); Content.Position=UDim2.new(0,106,0,32)
Content.BackgroundColor3=C.BG; Content.BorderSizePixel=0
Content.ScrollBarThickness=3; Content.ScrollBarImageColor3=C.AccD
Content.CanvasSize=UDim2.new(0,0,0,0); Content.AutomaticCanvasSize=Enum.AutomaticSize.Y
Content.ZIndex=51; Content.Parent=MenuF
local CLay=Instance.new("UIListLayout")
CLay.SortOrder=Enum.SortOrder.LayoutOrder; CLay.Padding=UDim.new(0,3); CLay.Parent=Content
local CPad=Instance.new("UIPadding")
CPad.PaddingLeft=UDim.new(0,8); CPad.PaddingRight=UDim.new(0,8)
CPad.PaddingTop=UDim.new(0,6); CPad.PaddingBottom=UDim.new(0,8); CPad.Parent=Content

-- StatusBar
local StatF=Instance.new("Frame")
StatF.Size=UDim2.new(1,0,0,22); StatF.Position=UDim2.new(0,0,1,-22)
StatF.BackgroundColor3=C.BG2; StatF.BorderSizePixel=0; StatF.ZIndex=52; StatF.Parent=MenuF
local StatTxt=Instance.new("TextLabel")
StatTxt.Size=UDim2.new(1,-10,1,0); StatTxt.Position=UDim2.new(0,8,0,0)
StatTxt.BackgroundTransparency=1; StatTxt.Text="FPS: 60  |  Rivals  |  ✓ OK"
StatTxt.Font=Enum.Font.Gotham; StatTxt.TextSize=10; StatTxt.TextColor3=C.TxtD
StatTxt.TextXAlignment=Enum.TextXAlignment.Left; StatTxt.ZIndex=53; StatTxt.Parent=StatF

-- ═══════════════════════════════════════════
-- §11  TAB SYSTEM
-- ═══════════════════════════════════════════
local tabs={}; local curTab=nil

local function mkSideBtn(icon,label,order)
    local btn=Instance.new("TextButton")
    btn.Size=UDim2.new(1,0,0,58); btn.BackgroundColor3=C.Side
    btn.BorderSizePixel=0; btn.Text=""; btn.LayoutOrder=order
    btn.AutoButtonColor=false; btn.ZIndex=52; btn.Parent=SideF
    Instance.new("UICorner",btn).CornerRadius=UDim.new(0,5)
    local ic=Instance.new("TextLabel")
    ic.Size=UDim2.new(1,0,0,26); ic.Position=UDim2.new(0,0,0,8)
    ic.BackgroundTransparency=1; ic.Text=icon; ic.Font=Enum.Font.GothamBold
    ic.TextSize=18; ic.TextColor3=C.TxtD; ic.TextXAlignment=Enum.TextXAlignment.Center
    ic.ZIndex=53; ic.Parent=btn
    local lbl=Instance.new("TextLabel")
    lbl.Size=UDim2.new(1,-4,0,16); lbl.Position=UDim2.new(0,2,0,36)
    lbl.BackgroundTransparency=1; lbl.Text=label
    lbl.Font=Enum.Font.Gotham; lbl.TextSize=10; lbl.TextColor3=C.TxtD
    lbl.TextXAlignment=Enum.TextXAlignment.Center
    lbl.TextTruncate=Enum.TextTruncate.None
    lbl.ZIndex=53; lbl.Parent=btn
    return btn,ic,lbl
end

local function mkTabFrame()
    local f=Instance.new("Frame"); f.Size=UDim2.new(1,0,0,0)
    f.AutomaticSize=Enum.AutomaticSize.Y; f.BackgroundTransparency=1
    f.Visible=false; f.ZIndex=52; f.Parent=Content
    local lay=Instance.new("UIListLayout")
    lay.SortOrder=Enum.SortOrder.LayoutOrder; lay.Padding=UDim.new(0,3); lay.Parent=f
    return f
end

local function switchTab(name)
    for n,t in pairs(tabs) do
        local on=(n==name)
        t.frame.Visible=on
        t.btn.BackgroundColor3=on and C.BG3 or C.Side
        t.ic.TextColor3=on and C.Acc or C.TxtD
        t.lbl.TextColor3=on and C.Acc or C.TxtD
    end
    curTab=name; Content.CanvasPosition=Vector2.zero
end

-- Separator
local sep=Instance.new("Frame"); sep.Size=UDim2.new(1,-8,0,1)
sep.BackgroundColor3=C.Brd; sep.BorderSizePixel=0; sep.LayoutOrder=3; sep.Parent=SideF

local tabDefs={
    {name="aim",    icon="⊕", label="Aimbot",  order=1},
    {name="visual", icon="◉", label="Visual",  order=2},
    {name="misc",   icon="⚙", label="Misc",    order=4},
    {name="cfg",    icon="≡", label="Config",  order=5},
}
for _,d in ipairs(tabDefs) do
    local frame=mkTabFrame()
    local btn,ic,lbl=mkSideBtn(d.icon,d.label,d.order)
    tabs[d.name]={frame=frame,btn=btn,ic=ic,lbl=lbl}
    btn.MouseButton1Click:Connect(function() switchTab(d.name) end)
end

-- ═══════════════════════════════════════════
-- §12  UI COMPONENTS
-- ═══════════════════════════════════════════
local function mkHeader(parent,text,order)
    local w=Instance.new("Frame"); w.Size=UDim2.new(1,0,0,22)
    w.BackgroundTransparency=1; w.LayoutOrder=order; w.ZIndex=52; w.Parent=parent
    local l=Instance.new("TextLabel"); l.Size=UDim2.new(1,-6,1,0); l.Position=UDim2.new(0,4,0,0)
    l.BackgroundTransparency=1; l.Text=text
    l.Font=Enum.Font.GothamBold; l.TextSize=10; l.TextColor3=C.Acc
    l.TextXAlignment=Enum.TextXAlignment.Left; l.ZIndex=53; l.Parent=w
    local line=Instance.new("Frame"); line.Size=UDim2.new(1,0,0,1); line.Position=UDim2.new(0,0,1,-1)
    line.BackgroundColor3=C.Brd; line.BorderSizePixel=0; line.ZIndex=53; line.Parent=w
end

local function mkRow(parent,order)
    local row=Instance.new("Frame"); row.Size=UDim2.new(1,0,0,28)
    row.BackgroundColor3=C.Row; row.BorderSizePixel=0
    row.LayoutOrder=order; row.ZIndex=53; row.Parent=parent
    Instance.new("UICorner",row).CornerRadius=UDim.new(0,4)
    local s=Instance.new("UIStroke"); s.Color=C.BrdL; s.Thickness=0.5; s.Parent=row
    local p=Instance.new("UIPadding")
    p.PaddingLeft=UDim.new(0,8); p.PaddingRight=UDim.new(0,8)
    p.PaddingTop=UDim.new(0,2); p.PaddingBottom=UDim.new(0,2); p.Parent=row
    return row
end

local function mkLbl(parent,text)
    local l=Instance.new("TextLabel")
    l.Size=UDim2.new(0.57,0,1,0)
    l.BackgroundTransparency=1; l.Text=text
    l.Font=Enum.Font.Gotham; l.TextSize=11; l.TextColor3=C.Txt
    l.TextXAlignment=Enum.TextXAlignment.Left
    l.TextTruncate=Enum.TextTruncate.None
    l.ZIndex=54; l.Parent=parent; return l
end

-- Toggle
local function mkToggle(parent,label,initVal,order,cb)
    local row=mkRow(parent,order); mkLbl(row,label)
    local sw=Instance.new("TextButton")
    sw.Size=UDim2.new(0,38,0,20); sw.Position=UDim2.new(1,-38,0.5,-10)
    sw.Text=""; sw.AutoButtonColor=false; sw.BorderSizePixel=0
    sw.BackgroundColor3=initVal and C.Acc or C.Off; sw.ZIndex=55; sw.Parent=row
    Instance.new("UICorner",sw).CornerRadius=UDim.new(1,0)
    local knob=Instance.new("Frame"); knob.Size=UDim2.new(0,14,0,14)
    knob.Position=initVal and UDim2.new(1,-16,0.5,-7) or UDim2.new(0,2,0.5,-7)
    knob.BackgroundColor3=Color3.new(1,1,1); knob.BorderSizePixel=0; knob.ZIndex=56; knob.Parent=sw
    Instance.new("UICorner",knob).CornerRadius=UDim.new(1,0)
    local state=initVal
    sw.MouseButton1Click:Connect(function()
        state=not state
        sw.BackgroundColor3=state and C.Acc or C.Off
        knob.Position=state and UDim2.new(1,-16,0.5,-7) or UDim2.new(0,2,0.5,-7)
        if cb then cb(state) end
    end)
    return sw
end

-- ─── Slider (global drag) ────────────────────────────
_sliderActive=nil   -- global
-- NOTE: UIS.InputChanged và UIS.InputEnded đã được kết nối ở §10
-- Thêm slider logic vào UIS.InputChanged hiện có (không tạo thêm connection)
-- Dùng wrapper function được gọi trong main connection

local function handleSlider(i)
    if _sliderActive and i.UserInputType==Enum.UserInputType.MouseMovement then
        local s=_sliderActive
        local abs=s.track.AbsolutePosition.X
        local w2=math.max(s.track.AbsoluteSize.X,1)
        local t=math.clamp((i.Position.X-abs)/w2,0,1)
        local val=math.round(s.min+t*(s.max-s.min))
        s.fill.Size=UDim2.new(t,0,1,0)
        s.thumb.Position=UDim2.new(t,-7,0.5,-7)
        s.valL.Text=tostring(val)..s.suf
        if s.cb then s.cb(val) end
    end
end

-- Thêm vào connection InputChanged đã có (patch)
local _prevChanged=UIS.InputChanged:Connect(function(i)
    handleSlider(i)
end)

local function mkSlider(parent,label,mn,mx,init,suf,order,cb)
    local row=mkRow(parent,order); mkLbl(row,label)
    -- value label
    local valL=Instance.new("TextLabel")
    valL.Size=UDim2.new(0,38,1,0); valL.Position=UDim2.new(1,-38,0,0)
    valL.BackgroundTransparency=1; valL.Text=tostring(init)..suf
    valL.Font=Enum.Font.GothamBold; valL.TextSize=10; valL.TextColor3=C.Acc
    valL.TextXAlignment=Enum.TextXAlignment.Right; valL.ZIndex=55; valL.Parent=row
    -- track
    local track=Instance.new("Frame")
    -- track chiếm khoảng giữa label(57%) và valL(38px)
    track.Size=UDim2.new(0.38,0,0,4); track.Position=UDim2.new(0.57,2,0.5,-2)
    track.BackgroundColor3=C.BG3; track.BorderSizePixel=0; track.ZIndex=55; track.Parent=row
    Instance.new("UICorner",track).CornerRadius=UDim.new(1,0)
    local ratio=(init-mn)/math.max(mx-mn,1)
    local fill=Instance.new("Frame"); fill.Size=UDim2.new(ratio,0,1,0)
    fill.BackgroundColor3=C.Acc; fill.BorderSizePixel=0; fill.ZIndex=56; fill.Parent=track
    Instance.new("UICorner",fill).CornerRadius=UDim.new(1,0)
    local thumb=Instance.new("Frame")
    thumb.Size=UDim2.new(0,14,0,14); thumb.Position=UDim2.new(ratio,-7,0.5,-7)
    thumb.BackgroundColor3=Color3.new(1,1,1); thumb.BorderSizePixel=0; thumb.ZIndex=57; thumb.Parent=track
    Instance.new("UICorner",thumb).CornerRadius=UDim.new(1,0)
    local ths=Instance.new("UIStroke"); ths.Color=C.Acc; ths.Thickness=1.5; ths.Parent=thumb
    -- Invisible hit area lớn hơn để dễ bắt
    local hit=Instance.new("TextButton")
    hit.Size=UDim2.new(1,0,0,20); hit.Position=UDim2.new(0,0,0.5,-10)
    hit.BackgroundTransparency=1; hit.Text=""; hit.ZIndex=58; hit.Parent=track
    hit.InputBegan:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 then
            _sliderActive={track=track,fill=fill,thumb=thumb,valL=valL,
                min=mn,max=mx,suf=suf,cb=cb}
        end
    end)
end

-- Dropdown
local _openDrop=nil
local function mkDropdown(parent,label,opts,initIdx,order,cb)
    local row=mkRow(parent,order); mkLbl(row,label)
    local selBtn=Instance.new("TextButton")
    selBtn.Size=UDim2.new(0.41,0,1,-4); selBtn.Position=UDim2.new(0.57,2,0,2)
    selBtn.BackgroundColor3=C.BG3; selBtn.Text=opts[initIdx].." ▾"
    selBtn.Font=Enum.Font.Gotham; selBtn.TextSize=10; selBtn.TextColor3=C.Txt
    selBtn.BorderSizePixel=0; selBtn.AutoButtonColor=false; selBtn.ZIndex=55; selBtn.Parent=row
    selBtn.TextTruncate=Enum.TextTruncate.AtEnd
    Instance.new("UICorner",selBtn).CornerRadius=UDim.new(0,3)
    local sstr=Instance.new("UIStroke"); sstr.Color=C.Brd; sstr.Thickness=0.5; sstr.Parent=selBtn
    local idx=initIdx; local panel=nil
    local function closePanel()
        if panel then panel:Destroy(); panel=nil end; _openDrop=nil
    end
    local function openPanel()
        if _openDrop then _openDrop() end; _openDrop=closePanel
        panel=Instance.new("Frame"); panel.BackgroundColor3=C.Drop
        panel.BorderSizePixel=0; panel.ZIndex=200; panel.Parent=SG
        Instance.new("UICorner",panel).CornerRadius=UDim.new(0,4)
        local ps=Instance.new("UIStroke"); ps.Color=C.Brd; ps.Thickness=1; ps.Parent=panel
        local lay=Instance.new("UIListLayout"); lay.SortOrder=Enum.SortOrder.LayoutOrder
        lay.Padding=UDim.new(0,1); lay.Parent=panel
        local ab=selBtn.AbsolutePosition; local sz=selBtn.AbsoluteSize
        panel.Position=UDim2.new(0,ab.X,0,ab.Y+sz.Y+2)
        panel.Size=UDim2.new(0,sz.X,0,#opts*22+4)
        for i,opt in ipairs(opts) do
            local item=Instance.new("TextButton")
            item.Size=UDim2.new(1,0,0,22); item.LayoutOrder=i
            item.BackgroundTransparency= i==idx and 0 or 1
            item.BackgroundColor3=C.BG3; item.Text=opt
            item.Font=Enum.Font.Gotham; item.TextSize=10
            item.TextColor3= i==idx and C.Acc or C.Txt
            item.BorderSizePixel=0; item.AutoButtonColor=false; item.ZIndex=201; item.Parent=panel
            local ip=Instance.new("UIPadding"); ip.PaddingLeft=UDim.new(0,8); ip.Parent=item
            item.MouseEnter:Connect(function() if i~=idx then item.BackgroundTransparency=0 end end)
            item.MouseLeave:Connect(function() if i~=idx then item.BackgroundTransparency=1 end end)
            item.MouseButton1Click:Connect(function()
                idx=i; selBtn.Text=opt.." ▾"; closePanel()
                if cb then cb(i,opt) end
            end)
        end
    end
    selBtn.MouseButton1Click:Connect(function()
        if panel then closePanel() else openPanel() end
    end)
    UIS.InputBegan:Connect(function(inp)
        if inp.UserInputType==Enum.UserInputType.MouseButton1 and panel then
            local ap=panel.AbsolutePosition; local as=panel.AbsoluteSize
            local mp=UIS:GetMouseLocation()
            if mp.X<ap.X or mp.X>ap.X+as.X or mp.Y<ap.Y or mp.Y>ap.Y+as.Y then
                closePanel()
            end
        end
    end)
end

-- ═══════════════════════════════════════════
-- §13  TAB CONTENT
-- ═══════════════════════════════════════════
-- ── AIMBOT ──────────────────────────────────
do
    local at=tabs["aim"].frame; local o=0; local function n() o=o+1; return o end
    mkHeader(at,"BẬT / TẮT",n())
    mkToggle(at,"Aimbot",CFG.AimOn,n(),function(v) CFG.AimOn=v; refreshFov() end)
    mkToggle(at,"Hiện vòng FOV",CFG.ShowFOV,n(),function(v) CFG.ShowFOV=v; refreshFov() end)
    mkHeader(at,"PHẠM VI",n())
    mkSlider(at,"FOV (px)",10,500,CFG.AimFOV,"",n(),function(v) CFG.AimFOV=v; refreshFov() end)
    mkSlider(at,"Tầm bắn (studs)",50,1200,CFG.AimRange,"",n(),function(v) CFG.AimRange=v end)
    mkHeader(at,"SMOOTH (không giật)",n())
    -- Smooth: hiển thị 1-99, map sang 0.01-0.30
    mkSlider(at,"Mượt (1=nhanh 99=chậm)",1,99,math.round(CFG.AimSmooth*300),"%",n(),function(v)
        CFG.AimSmooth=v/300  -- 1→0.003 cực nhanh, 99→0.33 rất mượt
    end)
    mkSlider(at,"Predict (ms)",0,200,CFG.AimPredMs,"ms",n(),function(v) CFG.AimPredMs=v end)
    mkHeader(at,"CHẾ ĐỘ",n())
    mkDropdown(at,"Kích hoạt",{"Giữ chuột phải (MB2)","Giữ chuột trái (MB1)","Luôn luôn"},1,n(),function(i)
        CFG.AimKey=({"MB2","MB1","Always"})[i] end)
    mkDropdown(at,"Ưu tiên",{"Gần tâm (FOV)","Gần nhất","Thấp HP"},1,n(),function(i)
        CFG.AimTarget=({"FOV","Closest","LowHP"})[i] end)
    mkDropdown(at,"Nhắm vào",{"Đầu (Head)","Thân (Root)","Ngực (UpperTorso)"},1,n(),function(i)
        CFG.AimPart=({"Head","HumanoidRootPart","UpperTorso"})[i] end)
    mkHeader(at,"AUTO FIRE",n())
    mkToggle(at,"Tự bắn khi aim vào",CFG.AimAutoFire,n(),function(v) CFG.AimAutoFire=v end)
    mkSlider(at,"Fire khi cách tâm (px)",1,30,CFG.AimFirePx,"px",n(),function(v) CFG.AimFirePx=v end)
end

-- ── VISUAL ──────────────────────────────────
do
    local vt=tabs["visual"].frame; local o=0; local function n() o=o+1; return o end
    mkHeader(vt,"BẬT / TẮT",n())
    mkToggle(vt,"Visual ESP",CFG.ESPOn,n(),function(v) CFG.ESPOn=v end)
    mkHeader(vt,"LOẠI ESP",n())
    mkToggle(vt,"Box 2D (chuẩn xác)",CFG.BoxESP,n(),function(v) CFG.BoxESP=v end)
    mkToggle(vt,"Tên nhân vật",CFG.NameESP,n(),function(v) CFG.NameESP=v end)
    mkToggle(vt,"Khoảng cách",CFG.DistESP,n(),function(v) CFG.DistESP=v end)
    mkToggle(vt,"Thanh máu",CFG.HealthESP,n(),function(v) CFG.HealthESP=v end)
    mkToggle(vt,"Đường kẻ (Tracer)",CFG.LineESP,n(),function(v) CFG.LineESP=v end)
    mkToggle(vt,"Highlight Chams",CFG.HighlightESP,n(),function(v) CFG.HighlightESP=v end)
    mkHeader(vt,"PHẠM VI",n())
    mkSlider(vt,"Tầm ESP (studs)",50,1500,CFG.ESPRange,"",n(),function(v) CFG.ESPRange=v end)
    mkHeader(vt,"MÀU",n())
    mkDropdown(vt,"Màu ESP",{"Đỏ","Trắng","Vàng","Xanh lá","Tím","Xanh dương"},1,n(),function(i)
        CFG.ESPColor=({
            Color3.fromRGB(255,55,55), Color3.new(1,1,1),
            Color3.fromRGB(255,220,0), Color3.fromRGB(55,220,55),
            Color3.fromRGB(180,55,255), Color3.fromRGB(55,150,255)
        })[i]
    end)
end

-- ── MISC ────────────────────────────────────
do
    local mt=tabs["misc"].frame; local o=0; local function n() o=o+1; return o end
    mkHeader(mt,"FPS / ĐỒ HỌA",n())
    mkToggle(mt,"FPS Boost (đồ họa thấp nhất)",CFG.FPSBoost,n(),function(v) CFG.FPSBoost=v; applyGfx() end)
    mkHeader(mt,"CHUYỂN ĐỘNG",n())
    mkToggle(mt,"Speed Hack",CFG.SpeedOn,n(),function(v) CFG.SpeedOn=v; applySpeed() end)
    mkSlider(mt,"Hệ số tốc độ",10,80,16,"x",n(),function(v) CFG.SpeedX=v/10; applySpeed() end)
    mkToggle(mt,"Nhảy vô hạn",CFG.InfJump,n(),function(v) CFG.InfJump=v; applySpeed() end)
    mkToggle(mt,"No Clip",CFG.NoClip,n(),function(v) CFG.NoClip=v; applyNoClip() end)
end

-- ── CONFIG ──────────────────────────────────
do
    local ct=tabs["cfg"].frame; local o=0; local function n() o=o+1; return o end
    mkHeader(ct,"PHÍM TẮT",n())
    for _,kr in ipairs({
        {"Mở / đóng menu","Insert"},
        {"Aimbot on/off","F1"},
        {"Visual on/off","F2"},
        {"FPS Boost","F3"},
    }) do
        local row=mkRow(ct,n()); mkLbl(row,kr[1])
        local chip=Instance.new("TextLabel"); chip.Size=UDim2.new(0,52,1,-6)
        chip.Position=UDim2.new(1,-54,0,3); chip.BackgroundColor3=C.AccD
        chip.Text=kr[2]; chip.Font=Enum.Font.GothamBold; chip.TextSize=10
        chip.TextColor3=C.AccH; chip.BorderSizePixel=0; chip.ZIndex=55; chip.Parent=row
        Instance.new("UICorner",chip).CornerRadius=UDim.new(0,9)
    end
    mkHeader(ct,"THÔNG TIN",n())
    local function infoRow(lab,val)
        local row=mkRow(ct,n()); mkLbl(row,lab)
        local v=Instance.new("TextLabel"); v.Size=UDim2.new(0.41,0,1,0)
        v.Position=UDim2.new(0.57,2,0,0); v.BackgroundTransparency=1
        v.Text=val; v.Font=Enum.Font.Gotham; v.TextSize=10; v.TextColor3=C.TxtD
        v.TextXAlignment=Enum.TextXAlignment.Right; v.ZIndex=55; v.Parent=row
    end
    infoRow("Phiên bản","v8.0")
    infoRow("Game","Rivals")
    infoRow("Executor",identifyexecutor and identifyexecutor() or "?")
end

-- ═══════════════════════════════════════════
-- §14  MENU TOGGLE
-- ═══════════════════════════════════════════
local menuOpen=false
local function toggleMenu(open)
    menuOpen=open; MenuF.Visible=open
    if open and not curTab then switchTab("aim") end
end
OrbBtn.MouseButton1Click:Connect(function() toggleMenu(not menuOpen) end)
CloseBtn.MouseButton1Click:Connect(function() toggleMenu(false) end)
MinBtn.MouseButton1Click:Connect(function()
    Content.Visible=not Content.Visible
    StatF.Visible=Content.Visible; SideF.Visible=Content.Visible
end)
UIS.InputBegan:Connect(function(i,gp)
    if gp then return end
    if     i.KeyCode==Enum.KeyCode.Insert then toggleMenu(not menuOpen)
    elseif i.KeyCode==Enum.KeyCode.F1 then CFG.AimOn=not CFG.AimOn; refreshFov()
    elseif i.KeyCode==Enum.KeyCode.F2 then CFG.ESPOn=not CFG.ESPOn
    elseif i.KeyCode==Enum.KeyCode.F3 then CFG.FPSBoost=not CFG.FPSBoost; applyGfx()
    end
end)

-- ═══════════════════════════════════════════
-- §15  FPS COUNTER
-- ═══════════════════════════════════════════
local fpsV,fpsN,fpsT=60,0,0
RS.RenderStepped:Connect(function(dt)
    fpsN=fpsN+1; fpsT=fpsT+dt
    if fpsT>=0.5 then fpsV=math.round(fpsN/fpsT); fpsN=0; fpsT=0 end
end)

-- ═══════════════════════════════════════════
-- §16  MAIN RENDER LOOP
-- ═══════════════════════════════════════════
RS.RenderStepped:Connect(function(dt)
    Cam=workspace.CurrentCamera or Cam

    -- FPS display
    FpsL.Text=string.format("%.0f fps",fpsV)
    FpsL.TextColor3= fpsV>80 and Color3.fromRGB(80,220,80)
        or fpsV>50 and Color3.fromRGB(220,200,60) or Color3.fromRGB(220,80,80)
    StatTxt.Text=string.format("FPS:%d  |  %s  |  %s",
        fpsV,
        CFG.AimOn and "🎯AIM" or "──",
        CFG.ESPOn and "👁ESP" or "──")

    -- ─── Aimbot ──────────────────────────────
    aimStep(dt)

    -- ─── ESP ─────────────────────────────────
    if not CFG.ESPOn then
        for p in pairs(pool) do hideEntry(p) end; return
    end

    local myChar=lp.Character; local myRoot=myChar and root(myChar)
    -- line từ đáy màn hình giữa
    local lineFrom=Vector2.new(Cam.ViewportSize.X/2, Cam.ViewportSize.Y)

    for _,player in ipairs(Players:GetPlayers()) do
        if player~=lp then
            local ch=player.Character
            local r=ch and root(ch)
            local h=ch and hum(ch)
            if not ch or not r or not h or h.Health<=0 then
                hideEntry(player)
            else
                local distV3=myRoot and (r.Position-myRoot.Position).Magnitude or 9999
                if distV3>CFG.ESPRange then
                    hideEntry(player)
                else
                    local e=getEntry(player)
                    attachEntry(player,e)

                    -- Name + dist
                    local showName=CFG.NameESP or CFG.DistESP
                    e.bb.Enabled=showName
                    if showName then
                        e.namL.Text=CFG.NameESP and player.DisplayName or ""
                        e.dstL.Text=CFG.DistESP and ("["..math.floor(distV3).."m]") or ""
                    end

                    -- Highlight
                    e.hl.Enabled=CFG.HighlightESP
                    e.hl.FillColor=CFG.ESPColor
                    e.hl.OutlineColor=CFG.ESPColor

                    -- Box 2D (GetBoundingBox = chuẩn xác)
                    if CFG.BoxESP then
                        local mnX,mnY,mxX,mxY=getBBox2D(ch)
                        if mnX then
                            setBox(e.box,mnX,mnY,mxX,mxY,CFG.ESPColor,1)
                            -- Health bar
                            if CFG.HealthESP then
                                local pct=math.clamp(h.Health/math.max(h.MaxHealth,1),0,1)
                                setHealthBar(e.hbg,e.hfg,mnX,mnY,mxX,mxY,pct)
                            else
                                e.hbg.Visible=false
                            end
                        else
                            hideBox(e.box); e.hbg.Visible=false
                        end
                    else
                        hideBox(e.box); e.hbg.Visible=false
                    end

                    -- Tracer line
                    if CFG.LineESP then
                        local sp,onScr=w2s(r.Position)
                        if onScr then
                            setLine(e.tracer,lineFrom,sp,CFG.ESPColor,1)
                        else
                            e.tracer.Visible=false
                        end
                    else
                        e.tracer.Visible=false
                    end
                end
            end
        end
    end

    -- Cleanup players đã rời
    for p in pairs(pool) do if not p.Parent then cleanEntry(p) end end
end)

Players.PlayerRemoving:Connect(function(p) cleanEntry(p) end)

-- ═══════════════════════════════════════════
-- INIT
-- ═══════════════════════════════════════════
switchTab("aim")
toggleMenu(true)
refreshFov()
