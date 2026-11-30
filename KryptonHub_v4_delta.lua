-- ============================================================
-- Krypton Hub · Rivals Edition  v3.0  — Redz UI Theme
-- Multi-executor: Delta, Synapse X, Fluxus, Krnl, Script-Ware
-- FIX: Delta loadstring global shim — getgenv() pull
-- ============================================================

-- ══════════════════════════════════════════════════════════════
-- DELTA COMPAT — Pull executor globals khi load qua loadstring
-- Khi loadstring() chạy, Delta sandbox cắt globals.
-- getgenv() trả về global env thực của executor.
-- ══════════════════════════════════════════════════════════════
local _GENV = (getgenv and getgenv()) or (getrenv and getrenv()) or _G
local function _pull(name)
    local v = rawget(_GENV, name)
    return v
end

-- Override các biến có thể bị nil trong loadstring env
local writefile        = writefile        or _pull("writefile")
local readfile         = readfile         or _pull("readfile")
local gethui           = gethui           or _pull("gethui")
local syn              = syn              or _pull("syn")
local request          = request          or _pull("request")
local http_request     = http_request     or _pull("http_request")
local mousemoverel     = mousemoverel     or _pull("mousemoverel")
local mouse1move       = mouse1move       or _pull("mouse1move")
local identifyexecutor = identifyexecutor or _pull("identifyexecutor")
local rconsoleprint    = rconsoleprint    or _pull("rconsoleprint")

-- ══════════════════════════════════════════════════════════════
-- DEBUG LAYER
-- ══════════════════════════════════════════════════════════════
local DEBUG_LOG = {}
local function dbg(tag, msg)
    local line = "[KryptonDebug]["..tag.."] "..tostring(msg)
    table.insert(DEBUG_LOG, line)
    pcall(print, line)
    if rconsoleprint then pcall(rconsoleprint, line.."\n") end
    if writefile then
        pcall(writefile, "KryptonHub_debug.txt", table.concat(DEBUG_LOG, "\n"))
    end
end

local function dbgPcall(tag, fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then
        dbg(tag, "THẤT BẠI: "..tostring(result))
        return false, result
    end
    dbg(tag, "OK")
    return true, result
end

dbg("BOOT", "Script bắt đầu chạy — executor: "..(identifyexecutor and identifyexecutor() or "không rõ"))
dbg("BOOT", "game.PlaceId = "..tostring(game.PlaceId))

-- Kiểm tra môi trường
dbg("ENV", "gethui        = "..tostring(gethui ~= nil))
dbg("ENV", "syn           = "..tostring(syn ~= nil))
dbg("ENV", "request       = "..tostring(request ~= nil))
dbg("ENV", "http_request  = "..tostring(http_request ~= nil))
dbg("ENV", "mousemoverel  = "..tostring(mousemoverel ~= nil))
dbg("ENV", "mouse1move    = "..tostring(mouse1move ~= nil))
dbg("ENV", "writefile     = "..tostring(writefile ~= nil))
dbg("ENV", "getgenv       = "..tostring(getgenv ~= nil))

-- ── Đợi game load ───────────────────────────────────────────
if not game:IsLoaded() then
    dbg("LOAD", "Đang chờ game load...")
    game.Loaded:Wait()
end
dbg("LOAD", "Game đã load xong")

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local lp = Players.LocalPlayer
if not lp then
    dbg("PLAYER", "Chờ LocalPlayer...")
    Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    lp = Players.LocalPlayer
end
dbg("PLAYER", "LocalPlayer = "..tostring(lp and lp.Name or "NIL"))

local Camera = workspace.CurrentCamera
dbg("CAMERA", "Camera = "..tostring(Camera ~= nil))

local lpgui
local ok_gui, err_gui = pcall(function()
    lpgui = lp:WaitForChild("PlayerGui", 15)
end)
if not ok_gui or not lpgui then
    dbg("PLAYERGUI", "THẤT BẠI: "..tostring(err_gui))
else
    dbg("PLAYERGUI", "OK — "..tostring(lpgui:GetFullName()))
end

-- ── Config ───────────────────────────────────────────────────
local CFG = {
    AimbotEnabled      = false,
    AimbotFOV          = 71,
    AimbotRange        = 300,
    AimbotCondition    = "OnShoot",
    AimbotMode         = "NearestCrosshair",
    AimbotHitPart      = "Head",
    ShowFOVCircle      = true,

    AimbotReactionMs   = 80,
    AimbotOvershoot    = 0.18,
    AimbotJitter       = 1.2,
    AimbotEaseIn       = 0.12,
    AimbotEaseOut      = 0.55,

    VisualEnabled = true,
    LineESP       = true,
    NameESP       = true,
    HealthESP     = true,
    HighlightESP  = false,
    ESPRange      = 500,

    ColEnemy  = Color3.fromRGB(255, 68, 68),
    ColHealth = Color3.fromRGB(34, 197, 94),

    FPSBoost        = false,
    GraphicsQuality = 1,
    SpeedHack       = false,
    SpeedFactor     = 1.0,
    InfJump         = false,
    NoClip          = false,
}
dbg("CFG", "Config OK")

-- ── Redz palette ─────────────────────────────────────────────
local R = {
    BG          = Color3.fromRGB(15, 10, 10),
    BG3         = Color3.fromRGB(30, 18, 18),
    Sidebar     = Color3.fromRGB(18, 12, 12),
    Titlebar    = Color3.fromRGB(20, 12, 12),
    StatusBG    = Color3.fromRGB(18, 10, 10),
    Row         = Color3.fromRGB(28, 16, 16),
    Accent      = Color3.fromRGB(220, 30, 30),
    AccentHov   = Color3.fromRGB(255, 55, 55),
    AccentDim   = Color3.fromRGB(120, 15, 15),
    Border      = Color3.fromRGB(70, 20, 20),
    BorderLight = Color3.fromRGB(55, 18, 18),
    Text        = Color3.fromRGB(230, 220, 220),
    TextDim     = Color3.fromRGB(160, 140, 140),
    Off         = Color3.fromRGB(55, 40, 40),
}

-- ── Utilities ────────────────────────────────────────────────
local function W2S(pos)
    local v, inView = Camera:WorldToViewportPoint(pos)
    return Vector2.new(v.X, v.Y), v.Z > 0, v.Z
end
local function GetRoot(char) return char and char:FindFirstChild("HumanoidRootPart") end
local function GetHum(char)  return char and char:FindFirstChildOfClass("Humanoid") end
local function Alive(p)
    local c = p.Character; local h = GetHum(c)
    return c and h and h.Health > 0
end
local function ScreenCenter()
    local v = Camera.ViewportSize
    return Vector2.new(v.X/2, v.Y/2)
end

-- ── FPS counter ──────────────────────────────────────────────
local fpsValue = 60
local fpsCount, fpsTimer = 0, 0
RunService.RenderStepped:Connect(function(dt)
    fpsCount = fpsCount + 1
    fpsTimer = fpsTimer + dt
    if fpsTimer >= 0.5 then
        fpsValue  = math.round(fpsCount / fpsTimer)
        fpsCount  = 0
        fpsTimer  = 0
    end
end)

-- ── ScreenGui (multi-executor) ───────────────────────────────
local _coreGui = game:GetService("CoreGui")
dbg("COREGUI", "CoreGui = "..tostring(_coreGui ~= nil))

local function _findOld(name)
    local a = _coreGui:FindFirstChild(name)
    if a then dbg("CLEANUP","Tìm thấy trong CoreGui"); return a end
    if gethui then
        local b = gethui():FindFirstChild(name)
        if b then dbg("CLEANUP","Tìm thấy trong gethui()"); return b end
    end
    if lpgui then
        local c = lpgui:FindFirstChild(name)
        if c then dbg("CLEANUP","Tìm thấy trong PlayerGui"); return c end
    end
end
local OLD = _findOld("KryptonHub")
if OLD then
    dbg("CLEANUP","Xóa KryptonHub cũ"); OLD:Destroy()
else
    dbg("CLEANUP","Lần đầu inject")
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name           = "KryptonHub"
ScreenGui.ResetOnSpawn   = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder   = 999
dbg("SCREENGUI","ScreenGui tạo xong, chưa gắn parent")

-- ── Multi-executor parent strategy ──────────────────────────
-- Delta: thử CoreGui TRỰC TIẾP trước (Delta cho phép pcall CoreGui)
local function _setGuiParent(sg)
    -- 1. CoreGui direct (Delta + hầu hết executor hiện đại)
    local ok1, e1 = pcall(function() sg.Parent = _coreGui end)
    if ok1 and sg.Parent then
        dbg("PARENT","CoreGui direct — OK. Parent = "..sg.Parent:GetFullName()); return
    end
    dbg("PARENT","CoreGui direct thất bại: "..tostring(e1))

    -- 2. gethui() (Synapse X, Script-Ware)
    if gethui then
        local ok2, e2 = pcall(function() sg.Parent = gethui() end)
        if ok2 and sg.Parent then
            dbg("PARENT","gethui() — OK. Parent = "..sg.Parent:GetFullName()); return
        end
        dbg("PARENT","gethui() thất bại: "..tostring(e2))
    end

    -- 3. syn.protect_gui (Synapse X cũ)
    if syn and syn.protect_gui then
        local ok3, e3 = pcall(function() syn.protect_gui(sg); sg.Parent = _coreGui end)
        if ok3 and sg.Parent then
            dbg("PARENT","syn.protect_gui — OK"); return
        end
        dbg("PARENT","syn.protect_gui thất bại: "..tostring(e3))
    end

    -- 4. Fallback: PlayerGui
    if lpgui then
        local ok4, e4 = pcall(function() sg.Parent = lpgui end)
        if ok4 and sg.Parent then
            dbg("PARENT","PlayerGui fallback — OK"); return
        end
        dbg("PARENT","PlayerGui thất bại: "..tostring(e4))
    end

    dbg("PARENT","TỔNG THẤT BẠI — không gắn được ScreenGui!")
end
_setGuiParent(ScreenGui)
dbg("SCREENGUI","Parent = "..tostring(ScreenGui.Parent and ScreenGui.Parent:GetFullName() or "NIL"))

-- ── ESP container ────────────────────────────────────────────
local ESPContainer = Instance.new("Frame")
ESPContainer.Size                   = UDim2.new(1,0,1,0)
ESPContainer.BackgroundTransparency = 1
ESPContainer.BorderSizePixel        = 0
ESPContainer.ZIndex                 = 1
ESPContainer.Parent                 = ScreenGui

-- ── Pool ESP ─────────────────────────────────────────────────
local pool = {}

local function GetOrMakeTag(player)
    if pool[player] then return pool[player] end
    local t = {}
    local bb = Instance.new("BillboardGui")
    bb.Name="KESP_"..player.Name; bb.Size=UDim2.new(0,120,0,36)
    bb.StudsOffset=Vector3.new(0,3,0); bb.AlwaysOnTop=true
    bb.ResetOnSpawn=false; bb.Enabled=false
    t.billboard=bb

    local nl=Instance.new("TextLabel")
    nl.Size=UDim2.new(1,0,0.5,0); nl.BackgroundTransparency=1
    nl.Text=player.DisplayName; nl.Font=Enum.Font.GothamBold
    nl.TextSize=13; nl.TextColor3=Color3.new(1,1,1)
    nl.TextStrokeColor3=Color3.new(0,0,0); nl.TextStrokeTransparency=0.3
    nl.TextXAlignment=Enum.TextXAlignment.Center; nl.Parent=bb
    t.nameLbl=nl

    local dl=Instance.new("TextLabel")
    dl.Size=UDim2.new(1,0,0.5,0); dl.Position=UDim2.new(0,0,0.5,0)
    dl.BackgroundTransparency=1; dl.Text=""
    dl.Font=Enum.Font.Gotham; dl.TextSize=11
    dl.TextColor3=Color3.fromRGB(220,180,180)
    dl.TextStrokeColor3=Color3.new(0,0,0); dl.TextStrokeTransparency=0.3
    dl.TextXAlignment=Enum.TextXAlignment.Center; dl.Parent=bb
    t.distLbl=dl

    local hl=Instance.new("Highlight")
    hl.FillColor=Color3.fromRGB(220,30,30); hl.OutlineColor=Color3.fromRGB(255,80,80)
    hl.FillTransparency=0.5; hl.OutlineTransparency=0; hl.Enabled=false
    t.highlight=hl

    pool[player]=t; return t
end

local function AttachESP(player)
    local t=GetOrMakeTag(player); local char=player.Character
    if not char then return end
    local head=char:FindFirstChild("Head")
    if head and t.billboard.Parent~=head then t.billboard.Parent=head end
    t.highlight.Adornee=char
    if t.highlight.Parent~=char then t.highlight.Parent=char end
end

local function HideESP(player)
    local t=pool[player]; if not t then return end
    if t.billboard then t.billboard.Enabled=false end
    if t.highlight  then t.highlight.Enabled=false  end
end

local function CleanESP(player)
    local t=pool[player]; if not t then return end
    if t.billboard and t.billboard.Parent then t.billboard:Destroy() end
    if t.highlight  and t.highlight.Parent  then t.highlight:Destroy()  end
    pool[player]=nil
end

-- ── FOV circle ───────────────────────────────────────────────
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

-- ── Line ESP ─────────────────────────────────────────────────
local linePool={}
local function GetLine(player)
    if linePool[player] then return linePool[player] end
    local f=Instance.new("Frame"); f.AnchorPoint=Vector2.new(0,0.5)
    f.BackgroundColor3=CFG.ColEnemy; f.BorderSizePixel=0; f.ZIndex=2; f.Parent=ESPContainer
    linePool[player]=f; return f
end
local function DrawLine(player,fromV2,toV2)
    local f=GetLine(player)
    local dx=toV2.X-fromV2.X; local dy=toV2.Y-fromV2.Y
    local len=math.sqrt(dx*dx+dy*dy); local ang=math.atan2(dy,dx)
    f.Position=UDim2.new(0,fromV2.X,0,fromV2.Y); f.Size=UDim2.new(0,len,0,1)
    f.Rotation=math.deg(ang); f.BackgroundColor3=CFG.ColEnemy
    f.Visible=CFG.LineESP and CFG.VisualEnabled
end
local function HideLine(player) local f=linePool[player]; if f then f.Visible=false end end
local function CleanLine(player) local f=linePool[player]; if f then f:Destroy(); linePool[player]=nil end end

-- ── Pro Aim Engine ────────────────────────────────────────────
local aimState={target=nil,reactionEnd=0,phase="idle",overshootDone=false,velocity=Vector2.zero}
local aimTotalDist=0; local RNG=Random.new()

local function RandJitter(mag)
    return Vector2.new((RNG:NextNumber()*2-1)*mag,(RNG:NextNumber()*2-1)*mag*0.6)
end
local function EasedAlpha(d,total)
    local t=1-math.clamp(d/math.max(total,1),0,1); return t*t*(3-2*t)
end
local function SelectTarget()
    local best,bestScore=nil,math.huge
    for _,p in ipairs(Players:GetPlayers()) do
        if p==lp or not Alive(p) then
            -- skip (continue replacement)
        else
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
    if not CFG.AimbotEnabled or not ShouldAim() then
        aimState.phase="idle"; aimState.target=nil; return
    end
    local tgt=SelectTarget()
    if tgt~=aimState.target then
        aimState.target=tgt; aimState.phase=tgt and "reacting" or "idle"
        aimState.reactionEnd=tick()+CFG.AimbotReactionMs/1000
        aimState.overshootDone=false; aimState.velocity=Vector2.zero
        if tgt then
            local part=tgt.Character:FindFirstChild(CFG.AimbotHitPart) or tgt.Character:FindFirstChild("Head")
            if part then
                local sp,inV=W2S(part.Position)
                if inV then aimTotalDist=(sp-ScreenCenter()).Magnitude end
            end
        end
        return
    end
    if not tgt or aimState.phase=="idle" then return end
    if aimState.phase=="reacting" then
        if tick()<aimState.reactionEnd then return end
        aimState.phase="moving"
    end
    local char=tgt.Character; if not char then aimState.phase="idle"; return end
    local part=char:FindFirstChild(CFG.AimbotHitPart) or char:FindFirstChild("Head")
    if not part then return end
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
    if mousemoverel then
        mousemoverel(aimState.velocity.X, aimState.velocity.Y)
    elseif mouse1move then
        mouse1move(aimState.velocity.X, aimState.velocity.Y)
    end
end

-- ── Misc ─────────────────────────────────────────────────────
local settingsService=game:GetService("UserGameSettings")
local function ApplyGraphics()
    if CFG.FPSBoost then
        settingsService.SavedQualityLevel=Enum.SavedQualitySetting.QualityLevel1
    else
        local lvl=Enum.SavedQualitySetting["QualityLevel"..CFG.GraphicsQuality]
        if lvl then settingsService.SavedQualityLevel=lvl end
    end
end
local _origWalkSpeed,_origJumpPower=16,50
local noClipConn
local function ApplySpeed()
    local char=lp.Character; local hum=char and GetHum(char); if not hum then return end
    hum.WalkSpeed=CFG.SpeedHack and (_origWalkSpeed*CFG.SpeedFactor) or _origWalkSpeed
    hum.JumpPower=CFG.InfJump and 999 or _origJumpPower
end
local function ApplyNoClip()
    if noClipConn then noClipConn:Disconnect(); noClipConn=nil end
    if not CFG.NoClip then
        local c=lp.Character
        if c then
            for _,p in ipairs(c:GetDescendants()) do
                if p:IsA("BasePart") then p.CanCollide=true end
            end
        end
        return
    end
    noClipConn=RunService.Stepped:Connect(function()
        local c=lp.Character; if not c then return end
        for _,p in ipairs(c:GetDescendants()) do
            if p:IsA("BasePart") then p.CanCollide=false end
        end
    end)
end

-- ══════════════════════════════════════════════════════════════
-- UI  —  Redz Theme
-- ══════════════════════════════════════════════════════════════
dbg("UI","Bắt đầu build UI...")

-- ── Orb ──────────────────────────────────────────────────────
local OrbFrame=Instance.new("Frame")
OrbFrame.Size=UDim2.new(0,130,0,42); OrbFrame.Position=UDim2.new(0,12,0,12)
OrbFrame.BackgroundColor3=R.BG; OrbFrame.BackgroundTransparency=0.05
OrbFrame.BorderSizePixel=0; OrbFrame.ZIndex=10; OrbFrame.Parent=ScreenGui
Instance.new("UICorner",OrbFrame).CornerRadius=UDim.new(1,0)
local OrbStroke=Instance.new("UIStroke")
OrbStroke.Color=R.Accent; OrbStroke.Thickness=1.3; OrbStroke.Transparency=0.35; OrbStroke.Parent=OrbFrame

local LogoCircle=Instance.new("Frame")
LogoCircle.Size=UDim2.new(0,42,0,42); LogoCircle.Position=UDim2.new(0,0,0,0)
LogoCircle.BackgroundColor3=R.Accent; LogoCircle.BorderSizePixel=0
LogoCircle.ClipsDescendants=true; LogoCircle.ZIndex=11; LogoCircle.Parent=OrbFrame
Instance.new("UICorner",LogoCircle).CornerRadius=UDim.new(1,0)
local cg=Instance.new("UIGradient")
cg.Color=ColorSequence.new{ColorSequenceKeypoint.new(0,Color3.fromRGB(255,60,60)),ColorSequenceKeypoint.new(1,Color3.fromRGB(140,10,10))}
cg.Rotation=135; cg.Parent=LogoCircle

local KLbl=Instance.new("TextLabel")
KLbl.Size=UDim2.new(0,24,1,-4); KLbl.Position=UDim2.new(0,2,0,2)
KLbl.BackgroundTransparency=1; KLbl.Text="K"; KLbl.Font=Enum.Font.GothamBold
KLbl.TextSize=22; KLbl.TextColor3=Color3.fromRGB(255,210,210)
KLbl.TextXAlignment=Enum.TextXAlignment.Center; KLbl.TextYAlignment=Enum.TextYAlignment.Center
KLbl.TextStrokeColor3=Color3.fromRGB(80,0,0); KLbl.TextStrokeTransparency=0.3
KLbl.ZIndex=12; KLbl.Parent=LogoCircle

local CLbl=Instance.new("TextLabel")
CLbl.Size=UDim2.new(0,20,1,-8); CLbl.Position=UDim2.new(0,20,0,4)
CLbl.BackgroundTransparency=1; CLbl.Text="C"; CLbl.Font=Enum.Font.GothamBold
CLbl.TextSize=18; CLbl.TextColor3=Color3.fromRGB(30,10,10)
CLbl.TextXAlignment=Enum.TextXAlignment.Center; CLbl.TextYAlignment=Enum.TextYAlignment.Center
CLbl.TextStrokeColor3=Color3.new(0,0,0); CLbl.TextStrokeTransparency=0.5
CLbl.ZIndex=12; CLbl.Parent=LogoCircle

local Crown=Instance.new("TextLabel")
Crown.Size=UDim2.new(0,14,0,10); Crown.Position=UDim2.new(0,24,0,2)
Crown.BackgroundTransparency=1; Crown.Text="♛"; Crown.Font=Enum.Font.GothamBold
Crown.TextSize=9; Crown.TextColor3=Color3.fromRGB(255,160,160)
Crown.TextXAlignment=Enum.TextXAlignment.Center; Crown.TextYAlignment=Enum.TextYAlignment.Center
Crown.ZIndex=12; Crown.Parent=LogoCircle

local FpsLabel=Instance.new("TextLabel")
FpsLabel.Size=UDim2.new(1,-50,1,0); FpsLabel.Position=UDim2.new(0,48,0,0)
FpsLabel.BackgroundTransparency=1; FpsLabel.Text="60fps"
FpsLabel.Font=Enum.Font.GothamBold; FpsLabel.TextSize=14
FpsLabel.TextColor3=Color3.fromRGB(80,220,80)
FpsLabel.TextXAlignment=Enum.TextXAlignment.Left; FpsLabel.TextYAlignment=Enum.TextYAlignment.Center
FpsLabel.ZIndex=11; FpsLabel.Parent=OrbFrame

local OrbBtn=Instance.new("TextButton")
OrbBtn.Size=UDim2.new(1,0,1,0); OrbBtn.BackgroundTransparency=1
OrbBtn.Text=""; OrbBtn.ZIndex=15; OrbBtn.Parent=OrbFrame
dbg("UI","Orb OK")

-- ── Menu window ───────────────────────────────────────────────
local MenuFrame=Instance.new("Frame")
MenuFrame.Size=UDim2.new(0,360,0,480); MenuFrame.Position=UDim2.new(0,12,0,62)
MenuFrame.BackgroundColor3=R.BG; MenuFrame.BorderSizePixel=0
MenuFrame.Visible=false; MenuFrame.ZIndex=20; MenuFrame.Parent=ScreenGui
Instance.new("UICorner",MenuFrame).CornerRadius=UDim.new(0,8)
local MS=Instance.new("UIStroke"); MS.Color=R.Border; MS.Thickness=1; MS.Parent=MenuFrame

local Shadow=Instance.new("Frame")
Shadow.Size=UDim2.new(1,10,1,10); Shadow.Position=UDim2.new(0,-5,0,5)
Shadow.BackgroundColor3=Color3.new(0,0,0); Shadow.BackgroundTransparency=0.55
Shadow.BorderSizePixel=0; Shadow.ZIndex=19; Shadow.Parent=MenuFrame
Instance.new("UICorner",Shadow).CornerRadius=UDim.new(0,10)

local TitleBar=Instance.new("Frame")
TitleBar.Size=UDim2.new(1,0,0,30); TitleBar.BackgroundColor3=R.Titlebar
TitleBar.BorderSizePixel=0; TitleBar.ZIndex=21; TitleBar.Parent=MenuFrame
Instance.new("UICorner",TitleBar).CornerRadius=UDim.new(0,8)
local TitleFill=Instance.new("Frame")
TitleFill.Size=UDim2.new(1,0,0.5,0); TitleFill.Position=UDim2.new(0,0,0.5,0)
TitleFill.BackgroundColor3=R.Titlebar; TitleFill.BorderSizePixel=0; TitleFill.ZIndex=21; TitleFill.Parent=TitleBar
local TL=Instance.new("Frame"); TL.Size=UDim2.new(1,0,0,1); TL.Position=UDim2.new(0,0,1,-1)
TL.BackgroundColor3=R.Border; TL.BorderSizePixel=0; TL.Parent=TitleBar

local TitleText=Instance.new("TextLabel")
TitleText.Size=UDim2.new(1,-100,1,0); TitleText.Position=UDim2.new(0,10,0,0)
TitleText.BackgroundTransparency=1; TitleText.Text="Krypton Hub — Rivals"
TitleText.Font=Enum.Font.GothamBold; TitleText.TextSize=12
TitleText.TextColor3=R.Text; TitleText.TextXAlignment=Enum.TextXAlignment.Left
TitleText.ZIndex=22; TitleText.Parent=TitleBar

local function MakeWinBtn(text,posX,hoverCol)
    local b=Instance.new("TextButton")
    b.Size=UDim2.new(0,46,1,0); b.Position=UDim2.new(1,posX,0,0)
    b.BackgroundTransparency=1; b.Text=text; b.Font=Enum.Font.Gotham
    b.TextSize=12; b.TextColor3=R.TextDim; b.AutoButtonColor=false; b.ZIndex=22; b.Parent=TitleBar
    b.MouseEnter:Connect(function() b.BackgroundTransparency=0; b.BackgroundColor3=hoverCol end)
    b.MouseLeave:Connect(function() b.BackgroundTransparency=1 end)
    return b
end
local MinBtn  =MakeWinBtn("─",-138,R.BG3)
local CloseBtn=MakeWinBtn("✕",-46,Color3.fromRGB(160,20,20))
CloseBtn.MouseEnter:Connect(function() CloseBtn.TextColor3=Color3.new(1,1,1) end)
CloseBtn.MouseLeave:Connect(function() CloseBtn.TextColor3=R.TextDim end)

local Sidebar=Instance.new("Frame")
Sidebar.Size=UDim2.new(0,110,1,-30); Sidebar.Position=UDim2.new(0,0,0,30)
Sidebar.BackgroundColor3=R.Sidebar; Sidebar.BorderSizePixel=0; Sidebar.ZIndex=21; Sidebar.Parent=MenuFrame
local SL=Instance.new("Frame"); SL.Size=UDim2.new(0,1,1,0); SL.Position=UDim2.new(1,-1,0,0)
SL.BackgroundColor3=R.Border; SL.BorderSizePixel=0; SL.Parent=Sidebar
local SideLayout=Instance.new("UIListLayout")
SideLayout.SortOrder=Enum.SortOrder.LayoutOrder; SideLayout.Padding=UDim.new(0,2); SideLayout.Parent=Sidebar
local SidePad=Instance.new("UIPadding")
SidePad.PaddingTop=UDim.new(0,5); SidePad.PaddingLeft=UDim.new(0,3); SidePad.PaddingRight=UDim.new(0,3); SidePad.Parent=Sidebar

local ContentFrame=Instance.new("ScrollingFrame")
ContentFrame.Size=UDim2.new(1,-110,1,-52); ContentFrame.Position=UDim2.new(0,110,0,30)
ContentFrame.BackgroundColor3=R.BG; ContentFrame.BorderSizePixel=0
ContentFrame.ScrollBarThickness=3; ContentFrame.ScrollBarImageColor3=R.AccentDim
ContentFrame.CanvasSize=UDim2.new(0,0,0,0); ContentFrame.AutomaticCanvasSize=Enum.AutomaticSize.Y
ContentFrame.ZIndex=21; ContentFrame.Parent=MenuFrame
local CL=Instance.new("UIListLayout"); CL.SortOrder=Enum.SortOrder.LayoutOrder; CL.Padding=UDim.new(0,3); CL.Parent=ContentFrame
local CP=Instance.new("UIPadding"); CP.PaddingLeft=UDim.new(0,8); CP.PaddingRight=UDim.new(0,8); CP.PaddingTop=UDim.new(0,6); CP.Parent=ContentFrame

local StatusBar=Instance.new("Frame")
StatusBar.Size=UDim2.new(1,0,0,22); StatusBar.Position=UDim2.new(0,0,1,-22)
StatusBar.BackgroundColor3=R.StatusBG; StatusBar.BorderSizePixel=0; StatusBar.ZIndex=22; StatusBar.Parent=MenuFrame
local STL=Instance.new("Frame"); STL.Size=UDim2.new(1,0,0,1)
STL.BackgroundColor3=R.Border; STL.BorderSizePixel=0; STL.Parent=StatusBar
local StatusText=Instance.new("TextLabel")
StatusText.Size=UDim2.new(1,-10,1,0); StatusText.Position=UDim2.new(0,8,0,0)
StatusText.BackgroundTransparency=1; StatusText.Text="FPS: 60  |  Rivals  |  ✓ OK"
StatusText.Font=Enum.Font.Gotham; StatusText.TextSize=10; StatusText.TextColor3=R.TextDim
StatusText.TextXAlignment=Enum.TextXAlignment.Left; StatusText.ZIndex=23; StatusText.Parent=StatusBar
dbg("UI","MenuFrame OK")

-- ── Tab system ────────────────────────────────────────────────
local tabs={}; local activeTab=nil

local function MakeSideBtn(icon,label,order)
    local btn=Instance.new("TextButton")
    btn.Size=UDim2.new(1,0,0,52); btn.BackgroundColor3=R.Sidebar
    btn.BorderSizePixel=0; btn.Text=""; btn.LayoutOrder=order
    btn.AutoButtonColor=false; btn.ZIndex=22; btn.Parent=Sidebar
    Instance.new("UICorner",btn).CornerRadius=UDim.new(0,5)
    local ic=Instance.new("TextLabel")
    ic.Size=UDim2.new(1,0,0,22); ic.Position=UDim2.new(0,0,0,6)
    ic.BackgroundTransparency=1; ic.Text=icon; ic.Font=Enum.Font.GothamBold
    ic.TextSize=16; ic.TextColor3=R.TextDim; ic.ZIndex=23; ic.Parent=btn
    local lbl=Instance.new("TextLabel")
    lbl.Size=UDim2.new(1,0,0,14); lbl.Position=UDim2.new(0,0,0,30)
    lbl.BackgroundTransparency=1; lbl.Text=label; lbl.Font=Enum.Font.Gotham
    lbl.TextSize=10; lbl.TextColor3=R.TextDim; lbl.ZIndex=23; lbl.Parent=btn
    return btn
end

local _tabFrameOrder=0
local function MakeTabFrame()
    _tabFrameOrder = _tabFrameOrder + 1
    local f=Instance.new("Frame"); f.Size=UDim2.new(1,0,0,0); f.AutomaticSize=Enum.AutomaticSize.Y
    f.BackgroundTransparency=1; f.Visible=false; f.ZIndex=22; f.LayoutOrder=_tabFrameOrder; f.Parent=ContentFrame
    local lay=Instance.new("UIListLayout"); lay.SortOrder=Enum.SortOrder.LayoutOrder; lay.Padding=UDim.new(0,3); lay.Parent=f
    return f
end

local function SwitchTab(name)
    for n,t in pairs(tabs) do
        local active=(n==name); t.frame.Visible=active
        t.btn.BackgroundColor3=active and R.BG3 or R.Sidebar
        local col=active and R.Accent or R.TextDim
        for _,ch in ipairs(t.btn:GetChildren()) do
            if ch:IsA("TextLabel") then ch.TextColor3=col end
        end
    end
    activeTab=name
    dbg("TAB","Chuyển sang tab: "..name)
end

local sep=Instance.new("Frame"); sep.Size=UDim2.new(1,-6,0,1)
sep.BackgroundColor3=R.Border; sep.BorderSizePixel=0; sep.LayoutOrder=3; sep.Parent=Sidebar

for _,def in ipairs({
    {name="aimbot",  icon="⊕",label="Aimbot", order=1},
    {name="visual",  icon="◉",label="Visual",  order=2},
    {name="misc",    icon="⚙",label="Misc",    order=4},
    {name="settings",icon="≡",label="Cài đặt", order=5},
}) do
    local frame=MakeTabFrame(); local btn=MakeSideBtn(def.icon,def.label,def.order)
    tabs[def.name]={frame=frame,btn=btn}
    btn.MouseButton1Click:Connect(function() SwitchTab(def.name) end)
end
dbg("UI","Tabs OK")

-- ── UI helpers ────────────────────────────────────────────────
local function MakeHeader(parent,text,order)
    local lbl=Instance.new("TextLabel"); lbl.Size=UDim2.new(1,0,0,16); lbl.BackgroundTransparency=1
    lbl.Text=text; lbl.Font=Enum.Font.GothamBold; lbl.TextSize=10; lbl.TextColor3=R.Accent
    lbl.TextXAlignment=Enum.TextXAlignment.Left; lbl.LayoutOrder=order; lbl.ZIndex=23; lbl.Parent=parent
    local line=Instance.new("Frame"); line.Size=UDim2.new(1,0,0,1); line.Position=UDim2.new(0,0,1,0)
    line.BackgroundColor3=R.Border; line.BorderSizePixel=0; line.Parent=lbl
end

local function MakeRow(parent,order)
    local row=Instance.new("Frame"); row.Size=UDim2.new(1,0,0,26); row.BackgroundColor3=R.Row
    row.BorderSizePixel=0; row.LayoutOrder=order; row.ZIndex=23; row.Parent=parent
    Instance.new("UICorner",row).CornerRadius=UDim.new(0,4)
    local s=Instance.new("UIStroke"); s.Color=R.BorderLight; s.Thickness=0.5; s.Parent=row
    local pad=Instance.new("UIPadding"); pad.PaddingLeft=UDim.new(0,6); pad.PaddingRight=UDim.new(0,6)
    pad.PaddingTop=UDim.new(0,2); pad.PaddingBottom=UDim.new(0,2); pad.Parent=row
    return row
end

local function MakeLbl(parent,text,x,w)
    local lbl=Instance.new("TextLabel"); lbl.Size=UDim2.new(0,w,1,0); lbl.Position=UDim2.new(0,x,0,0)
    lbl.BackgroundTransparency=1; lbl.Text=text; lbl.Font=Enum.Font.Gotham
    lbl.TextSize=11; lbl.TextColor3=R.Text; lbl.TextXAlignment=Enum.TextXAlignment.Left
    lbl.ZIndex=24; lbl.Parent=parent; return lbl
end

local function MakeToggle(parent,labelText,initVal,order,callback)
    local row=MakeRow(parent,order); MakeLbl(row,labelText,0,170)
    local sw=Instance.new("TextButton"); sw.Size=UDim2.new(0,34,0,16); sw.Position=UDim2.new(1,-34,0.5,-8)
    sw.Text=""; sw.AutoButtonColor=false; sw.BorderSizePixel=0
    sw.BackgroundColor3=initVal and R.Accent or R.Off; sw.ZIndex=25; sw.Parent=row
    Instance.new("UICorner",sw).CornerRadius=UDim.new(1,0)
    local knob=Instance.new("Frame"); knob.Size=UDim2.new(0,12,0,12)
    knob.Position=initVal and UDim2.new(1,-14,0.5,-6) or UDim2.new(0,2,0.5,-6)
    knob.BackgroundColor3=Color3.new(1,1,1); knob.BorderSizePixel=0; knob.ZIndex=26; knob.Parent=sw
    Instance.new("UICorner",knob).CornerRadius=UDim.new(1,0)
    local state=initVal
    sw.MouseButton1Click:Connect(function()
        state=not state; sw.BackgroundColor3=state and R.Accent or R.Off
        knob.Position=state and UDim2.new(1,-14,0.5,-6) or UDim2.new(0,2,0.5,-6)
        if callback then callback(state) end
    end)
end

local function MakeSlider(parent,labelText,min,max,initVal,suffix,order,callback)
    local row=MakeRow(parent,order); MakeLbl(row,labelText,0,90)
    local valLbl=Instance.new("TextLabel"); valLbl.Size=UDim2.new(0,40,1,0); valLbl.Position=UDim2.new(1,-40,0,0)
    valLbl.BackgroundTransparency=1; valLbl.Text=tostring(initVal)..suffix
    valLbl.Font=Enum.Font.GothamBold; valLbl.TextSize=11; valLbl.TextColor3=R.Accent
    valLbl.TextXAlignment=Enum.TextXAlignment.Right; valLbl.ZIndex=25; valLbl.Parent=row
    local track=Instance.new("Frame"); track.Size=UDim2.new(1,-140,0,3); track.Position=UDim2.new(0,94,0.5,-1)
    track.BackgroundColor3=R.BG3; track.BorderSizePixel=0; track.ZIndex=25; track.Parent=row
    Instance.new("UICorner",track).CornerRadius=UDim.new(1,0)
    local ratio=(initVal-min)/(max-min)
    local fill=Instance.new("Frame"); fill.Size=UDim2.new(ratio,0,1,0); fill.BackgroundColor3=R.Accent
    fill.BorderSizePixel=0; fill.ZIndex=26; fill.Parent=track
    Instance.new("UICorner",fill).CornerRadius=UDim.new(1,0)
    local thumb=Instance.new("TextButton"); thumb.Size=UDim2.new(0,13,0,13); thumb.Position=UDim2.new(ratio,-6,0.5,-6)
    thumb.BackgroundColor3=Color3.new(1,1,1); thumb.Text=""; thumb.AutoButtonColor=false
    thumb.BorderSizePixel=0; thumb.ZIndex=27; thumb.Parent=track
    Instance.new("UICorner",thumb).CornerRadius=UDim.new(1,0)
    local ts=Instance.new("UIStroke"); ts.Color=R.Accent; ts.Thickness=1.5; ts.Parent=thumb
    local dragging=false
    thumb.MouseButton1Down:Connect(function() dragging=true end)
    UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 then dragging=false end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if dragging and i.UserInputType==Enum.UserInputType.MouseMovement then
            local abs=track.AbsolutePosition.X; local w2=track.AbsoluteSize.X
            local t2=math.clamp((i.Position.X-abs)/w2,0,1)
            local val=math.round(min+t2*(max-min))
            fill.Size=UDim2.new(t2,0,1,0); thumb.Position=UDim2.new(t2,-6,0.5,-6)
            valLbl.Text=tostring(val)..suffix
            if callback then callback(val) end
        end
    end)
end

local function MakeDropdown(parent,labelText,options,initIdx,order,callback)
    local row=MakeRow(parent,order); MakeLbl(row,labelText,0,90)
    local sel=Instance.new("TextButton"); sel.Size=UDim2.new(1,-98,1,-4); sel.Position=UDim2.new(0,94,0,2)
    sel.BackgroundColor3=R.BG3; sel.Text=options[initIdx].." ▾"; sel.Font=Enum.Font.Gotham
    sel.TextSize=10; sel.TextColor3=R.Text; sel.BorderSizePixel=0; sel.AutoButtonColor=false
    sel.ZIndex=25; sel.Parent=row
    Instance.new("UICorner",sel).CornerRadius=UDim.new(0,3)
    local ss=Instance.new("UIStroke"); ss.Color=R.Border; ss.Thickness=0.5; ss.Parent=sel
    local idx=initIdx
    sel.MouseButton1Click:Connect(function()
        idx=idx%#options+1; sel.Text=options[idx].." ▾"
        if callback then callback(idx,options[idx]) end
    end)
end

-- ── Aimbot tab ────────────────────────────────────────────────
local at=tabs["aimbot"].frame; local ao=0; local function an() ao=ao+1; return ao end
MakeHeader(at,"Bật / tắt",an()); MakeToggle(at,"Aimbot",CFG.AimbotEnabled,an(),function(v) CFG.AimbotEnabled=v end)
MakeHeader(at,"Phạm vi",an())
MakeSlider(at,"FOV",10,180,CFG.AimbotFOV,"°",an(),function(v) CFG.AimbotFOV=v; UpdateFOVCircle() end)
MakeSlider(at,"Tầm bắn",0,1000,CFG.AimbotRange,"m",an(),function(v) CFG.AimbotRange=v end)
MakeHeader(at,"Điều kiện",an())
MakeDropdown(at,"Bắn khi",{"Chỉ khi bắn","Giữ chuột phải","Tự động","Luôn luôn"},1,an(),function(i)
    local m={"OnShoot","RightHold","Auto","Always"}; CFG.AimbotCondition=m[i] end)
MakeDropdown(at,"Chế độ",{"Gần tâm ngắm","Yếu nhất","Gần nhất","Xa nhất"},1,an(),function(i)
    local m={"NearestCrosshair","Weakest","Nearest","Farthest"}; CFG.AimbotMode=m[i] end)
MakeDropdown(at,"Bắn vào",{"Đầu","Thân","Chân","Tay"},1,an(),function(i)
    local m={"Head","HumanoidRootPart","LeftFoot","LeftHand"}; CFG.AimbotHitPart=m[i] end)
MakeHeader(at,"Pro Aim",an())
MakeToggle(at,"Hiện vòng FOV",CFG.ShowFOVCircle,an(),function(v) CFG.ShowFOVCircle=v; UpdateFOVCircle() end)
MakeSlider(at,"Reaction (ms)",0,300,CFG.AimbotReactionMs,"ms",an(),function(v) CFG.AimbotReactionMs=v end)
MakeSlider(at,"Overshoot",0,10,2,"",an(),function(v) CFG.AimbotOvershoot=v/10 end)
MakeSlider(at,"Jitter",0,10,2,"",an(),function(v) CFG.AimbotJitter=v*0.6 end)
MakeSlider(at,"Ease speed",1,10,3,"",an(),function(v) CFG.AimbotEaseIn=v/100; CFG.AimbotEaseOut=v/10*0.55 end)

-- ── Visual tab ────────────────────────────────────────────────
local vt=tabs["visual"].frame; local vo=0; local function vn() vo=vo+1; return vo end
MakeHeader(vt,"Bật / tắt",vn()); MakeToggle(vt,"Visual ESP",CFG.VisualEnabled,vn(),function(v) CFG.VisualEnabled=v end)
MakeHeader(vt,"Phạm vi",vn()); MakeSlider(vt,"Tầm ESP",0,1000,CFG.ESPRange,"m",vn(),function(v) CFG.ESPRange=v end)
MakeHeader(vt,"ESP",vn())
MakeToggle(vt,"Đường ESP",CFG.LineESP,vn(),function(v) CFG.LineESP=v end)
MakeToggle(vt,"Tên + khoảng cách",CFG.NameESP,vn(),function(v) CFG.NameESP=v end)
MakeToggle(vt,"Thanh máu",CFG.HealthESP,vn(),function(v) CFG.HealthESP=v end)
MakeToggle(vt,"Highlight (glow)",CFG.HighlightESP,vn(),function(v) CFG.HighlightESP=v end)
MakeHeader(vt,"Màu enemy",vn())
MakeDropdown(vt,"Màu",{"Đỏ","Trắng","Vàng","Cam"},1,vn(),function(i)
    local m={Color3.fromRGB(255,68,68),Color3.new(1,1,1),Color3.fromRGB(255,220,0),Color3.fromRGB(255,140,0)}
    CFG.ColEnemy=m[i] end)

-- ── Misc tab ──────────────────────────────────────────────────
local mt2=tabs["misc"].frame; local mo=0; local function mn() mo=mo+1; return mo end
MakeHeader(mt2,"FPS",mn()); MakeToggle(mt2,"FPS Boost",CFG.FPSBoost,mn(),function(v) CFG.FPSBoost=v; ApplyGraphics() end)
MakeDropdown(mt2,"Đồ họa",{"Thấp nhất","Thấp","Trung bình","Cao","Tối đa"},1,mn(),function(i)
    CFG.GraphicsQuality=i*2-1; if not CFG.FPSBoost then ApplyGraphics() end end)
MakeHeader(mt2,"Chuyển động",mn())
MakeToggle(mt2,"Speed hack",CFG.SpeedHack,mn(),function(v) CFG.SpeedHack=v; ApplySpeed() end)
MakeSlider(mt2,"Hệ số speed",10,50,10,"x",mn(),function(v) CFG.SpeedFactor=v/10; ApplySpeed() end)
MakeToggle(mt2,"Infinite jump",CFG.InfJump,mn(),function(v) CFG.InfJump=v; ApplySpeed() end)
MakeToggle(mt2,"No clip",CFG.NoClip,mn(),function(v) CFG.NoClip=v; ApplyNoClip() end)

-- ── Settings tab ──────────────────────────────────────────────
local st2=tabs["settings"].frame; local so=0; local function sn() so=so+1; return so end
MakeHeader(st2,"Phím tắt",sn())
for _,kr in ipairs({{"Mở menu","Insert"},{"Aimbot","F1"},{"Visual","F2"},{"FPS Boost","F3"}}) do
    local row=MakeRow(st2,sn()); MakeLbl(row,kr[1],0,170)
    local chip=Instance.new("TextLabel"); chip.Size=UDim2.new(0,50,1,-4); chip.Position=UDim2.new(1,-52,0,2)
    chip.BackgroundColor3=R.AccentDim; chip.Text=kr[2]; chip.Font=Enum.Font.GothamBold
    chip.TextSize=10; chip.TextColor3=R.AccentHov; chip.BorderSizePixel=0; chip.ZIndex=25; chip.Parent=row
    Instance.new("UICorner",chip).CornerRadius=UDim.new(0,9)
end
MakeHeader(st2,"Thông tin",sn())
local ir=MakeRow(st2,sn()); MakeLbl(ir,"Phiên bản",0,120)
local ver=Instance.new("TextLabel"); ver.Size=UDim2.new(0,80,1,0); ver.Position=UDim2.new(1,-80,0,0)
ver.BackgroundTransparency=1; ver.Text="v3.0.0 (Delta fix)"; ver.Font=Enum.Font.Gotham
ver.TextSize=10; ver.TextColor3=R.TextDim; ver.TextXAlignment=Enum.TextXAlignment.Right
ver.ZIndex=25; ver.Parent=ir
dbg("UI","Tất cả tab content OK")

-- ── Toggle / drag ─────────────────────────────────────────────
local menuOpen=false
local function ToggleMenu(open)
    menuOpen=open; MenuFrame.Visible=open
    if open and not activeTab then SwitchTab("aimbot") end
    dbg("MENU","ToggleMenu("..tostring(open)..")")
end

OrbBtn.MouseButton1Click:Connect(function()
    dbg("INPUT","OrbBtn clicked"); ToggleMenu(not menuOpen)
end)
CloseBtn.MouseButton1Click:Connect(function()
    dbg("INPUT","CloseBtn clicked"); ToggleMenu(false)
end)
MinBtn.MouseButton1Click:Connect(function()
    ContentFrame.Visible=not ContentFrame.Visible
    StatusBar.Visible=ContentFrame.Visible; Sidebar.Visible=ContentFrame.Visible
    dbg("INPUT","MinBtn — minimized="..tostring(not ContentFrame.Visible))
end)

local draggingMenu,dragStart,startPos=false,nil,nil
TitleBar.InputBegan:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 then
        draggingMenu=true; dragStart=i.Position; startPos=MenuFrame.Position
    end
end)
TitleBar.InputEnded:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 then draggingMenu=false end
end)
UserInputService.InputChanged:Connect(function(i)
    if draggingMenu and i.UserInputType==Enum.UserInputType.MouseMovement then
        local d=i.Position-dragStart
        MenuFrame.Position=UDim2.new(startPos.X.Scale,startPos.X.Offset+d.X,startPos.Y.Scale,startPos.Y.Offset+d.Y)
    end
end)

UserInputService.InputBegan:Connect(function(i,gp)
    if gp then return end
    if     i.KeyCode==Enum.KeyCode.Insert then
        dbg("INPUT","Insert → toggle"); ToggleMenu(not menuOpen)
    elseif i.KeyCode==Enum.KeyCode.F1 then
        CFG.AimbotEnabled=not CFG.AimbotEnabled; dbg("INPUT","F1 Aimbot="..tostring(CFG.AimbotEnabled))
    elseif i.KeyCode==Enum.KeyCode.F2 then
        CFG.VisualEnabled=not CFG.VisualEnabled; dbg("INPUT","F2 Visual="..tostring(CFG.VisualEnabled))
    elseif i.KeyCode==Enum.KeyCode.F3 then
        CFG.FPSBoost=not CFG.FPSBoost; ApplyGraphics(); dbg("INPUT","F3 FPSBoost="..tostring(CFG.FPSBoost))
    end
end)

-- ── Khởi động ─────────────────────────────────────────────────
dbg("STARTUP","Gọi SwitchTab(aimbot)")
SwitchTab("aimbot")
dbg("STARTUP","Gọi ToggleMenu(true)")
ToggleMenu(true)
dbg("STARTUP","Gọi UpdateFOVCircle()")
UpdateFOVCircle()

dbg("FINAL","ScreenGui.Parent = "..tostring(ScreenGui.Parent and ScreenGui.Parent:GetFullName() or "NIL"))
dbg("FINAL","OrbFrame.Visible = "..tostring(OrbFrame.Visible))
dbg("FINAL","MenuFrame.Visible = "..tostring(MenuFrame.Visible))
dbg("FINAL","Script load hoàn tất — UI đã sẵn sàng")

-- ── Main loop ─────────────────────────────────────────────────
RunService.RenderStepped:Connect(function()
    FpsLabel.Text=string.format("%.0ffps",fpsValue)
    FpsLabel.TextColor3=
        fpsValue>80 and Color3.fromRGB(80,220,80) or
        fpsValue>50 and Color3.fromRGB(220,200,60) or Color3.fromRGB(220,80,80)
    StatusText.Text="FPS: "..fpsValue.."  |  Rivals  |  ✓ OK"
    ProAimStep()
    local localChar=lp.Character; local localRoot=localChar and GetRoot(localChar)
    local lineTop=Vector2.new(Camera.ViewportSize.X/2,0)
    for _,player in ipairs(Players:GetPlayers()) do
        if player~=lp then
            local char=player.Character; local root=char and GetRoot(char); local hum=char and GetHum(char)
            if not CFG.VisualEnabled or not char or not root or not hum or hum.Health<=0 then
                HideESP(player); HideLine(player)
            else
                local dist=localRoot and (root.Position-localRoot.Position).Magnitude or math.huge
                if dist>CFG.ESPRange then
                    HideESP(player); HideLine(player)
                else
                    local sp,inView=W2S(root.Position)
                    if not inView then
                        HideESP(player); HideLine(player)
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
    for p,_ in pairs(pool) do
        if not p.Parent then CleanESP(p); CleanLine(p) end
    end
end)

Players.PlayerRemoving:Connect(function(p) CleanESP(p); CleanLine(p) end)
