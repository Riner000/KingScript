local _GENV = (getgenv and getgenv()) or (getrenv and getrenv()) or _G
local function _pull(n) return rawget(_GENV, n) end

local writefile        = writefile        or _pull("writefile")
local gethui           = gethui           or _pull("gethui")
local syn              = syn              or _pull("syn")
local mousemoverel     = mousemoverel     or _pull("mousemoverel")
local identifyexecutor = identifyexecutor or _pull("identifyexecutor")
local rconsoleprint    = rconsoleprint    or _pull("rconsoleprint")

local SESSION_KEY = "__KRYPTON_HUB_SESSION__"
local prevSession = rawget(_GENV, SESSION_KEY)
if prevSession and type(prevSession) == "table" and type(prevSession.Destroy) == "function" then
    pcall(function()
        prevSession:Destroy("Re-executed")
    end)
end

local LOG = {}
local LOG_LIMIT = 200
local VALID_LEVELS = {
    INFO  = true,
    WARN  = true,
    ERROR = true,
    FATAL = true,
}
local LOG_FILE = "KryptonHub_debug.txt"
local lastWrittenLogCount = 0
local lastFileWriteClock = 0
local FILE_WRITE_MIN_INTERVAL = 2.0
local fileWriteDisabled = false

local function formatTimestamp()
    local okClock, clockVal = pcall(os.clock)
    local clockStr = okClock and string.format("%.3f", clockVal) or "0.000"
    local okDate, dateStr = pcall(os.date, "%Y-%m-%d %H:%M:%S")
    if okDate and type(dateStr) == "string" and #dateStr > 0 then
        return string.format("%s [+%ss]", dateStr, clockStr)
    end
    return string.format("+%ss", clockStr)
end

local function safeClock()
    local ok, val = pcall(os.clock)
    return (ok and type(val) == "number") and val or 0
end

local function flushLogToFile(force)
    if fileWriteDisabled or type(writefile) ~= "function" then
        return
    end
    if #LOG == 0 then
        return
    end
    if not force and #LOG == lastWrittenLogCount then
        return
    end
    local now = safeClock()
    if not force and (now - lastFileWriteClock) < FILE_WRITE_MIN_INTERVAL then
        return
    end
    local okWrite, errWrite = pcall(writefile, LOG_FILE, table.concat(LOG, "\n"))
    if okWrite then
        lastWrittenLogCount = #LOG
        lastFileWriteClock = now
    else
        fileWriteDisabled = true
        local warnLine = string.format(
            "[%s][Krypton][WARN][LOG_IO] writefile failed (%s), file logging disabled for session",
            formatTimestamp(),
            tostring(errWrite)
        )
        table.insert(LOG, warnLine)
        while #LOG > LOG_LIMIT do
            table.remove(LOG, 1)
        end
        pcall(print, warnLine)
        if type(rconsoleprint) == "function" then
            pcall(rconsoleprint, warnLine .. "\n")
        end
    end
end

local isLogging = false
local function dbg(level, tag, msg)
    if isLogging then return end
    isLogging = true
    local okLog, errLog = pcall(function()
        local lvl = tostring(level or "INFO"):upper()
        if not VALID_LEVELS[lvl] then
            lvl = "INFO"
        end
        local cleanTag = tostring(tag or "GENERAL")
        local cleanMsg = tostring(msg or "")
        local body = string.format("[Krypton][%s][%s] %s", lvl, cleanTag, cleanMsg)
        local s = string.format("[%s]%s", formatTimestamp(), body)

        local prevEntry = LOG[#LOG]
        if type(prevEntry) == "string" and #prevEntry >= #body then
            if string.sub(prevEntry, #prevEntry - #body + 1) == body then
                return
            end
        end

        table.insert(LOG, s)
        while #LOG > LOG_LIMIT do
            table.remove(LOG, 1)
        end
        if lastWrittenLogCount > #LOG then
            lastWrittenLogCount = #LOG
        end

        pcall(print, s)
        if type(rconsoleprint) == "function" then
            pcall(rconsoleprint, s .. "\n")
        end

        local forceFlush = (lvl == "ERROR" or lvl == "FATAL")
        flushLogToFile(forceFlush)
    end)
    isLogging = false
    if not okLog then
        pcall(print, "[Krypton][WARN][LOGGER] Internal logger error: " .. tostring(errLog))
    end
end

local function safeCall(tag, fn, ...)
    if type(fn) ~= "function" then
        dbg("ERROR", tag, "safeCall received non-function target: " .. tostring(type(fn)))
        return false, nil
    end
    local ok, res1, res2, res3 = pcall(fn, ...)
    if not ok then
        dbg("ERROR", tag, tostring(res1))
        return false, nil
    end
    return true, res1, res2, res3
end

if not game:IsLoaded() then
    dbg("INFO", "BOOT", "Waiting for game:IsLoaded()")
    local okLoaded, errLoaded = pcall(function()
        game.Loaded:Wait()
    end)
    if not okLoaded then
        dbg("WARN", "BOOT", "game.Loaded:Wait() failed: " .. tostring(errLoaded))
    end
end

local function getSvc(name)
    local ok, svc = pcall(game.GetService, game, name)
    return ok and svc or nil
end

local Players          = getSvc("Players")
local RunService       = getSvc("RunService")
local UserInputService = getSvc("UserInputService")
local Lighting         = getSvc("Lighting")
local CoreGui          = getSvc("CoreGui")

if not Players or not RunService or not UserInputService then
    dbg("FATAL", "BOOT", "Required core services unavailable")
    flushLogToFile(true)
    return
end

local lp = Players.LocalPlayer
if not lp then
    dbg("INFO", "BOOT", "LocalPlayer nil at startup, waiting up to 15s")
    local deadline = os.clock() + 15
    while not lp and os.clock() < deadline do
        local remaining = deadline - os.clock()
        if remaining <= 0 then break end
        local propChanged = Players:GetPropertyChangedSignal("LocalPlayer")
        local done = false
        local waitConn = propChanged:Connect(function()
            done = true
        end)
        local waitStart = os.clock()
        while not done and not Players.LocalPlayer and (os.clock() - waitStart) < math.min(remaining, 1.0) do
            task.wait(0.05)
        end
        if waitConn then
            waitConn:Disconnect()
        end
        lp = Players.LocalPlayer
    end
end
if not lp then
    dbg("FATAL", "BOOT", "LocalPlayer unavailable after 15s timeout")
    flushLogToFile(true)
    return
end

local lpgui = nil
do
    local ok, res = safeCall("BOOT.PlayerGui", function()
        return lp:WaitForChild("PlayerGui", 15)
    end)
    if ok and res then
        lpgui = res
    else
        dbg("WARN", "BOOT.PlayerGui", "PlayerGui unavailable within timeout; fallback GUI containers will be evaluated")
    end
end

local Camera = nil
do
    local okCam, resCam = pcall(function() return workspace.CurrentCamera end)
    if okCam then Camera = resCam end
end

local Session = {
    Alive = true,
    Destroying = false,
    Connections = {},
    CleanupTasks = {},
    Instances = {},
}

function Session.TrackConn(conn)
    if conn then
        if not Session.Alive then
            pcall(function() conn:Disconnect() end)
            dbg("WARN", "SESSION.TrackConn", "Disconnected connection added after Session became inactive")
            return nil
        end
        table.insert(Session.Connections, conn)
    end
    return conn
end

function Session.TrackInst(inst)
    if inst then
        if not Session.Alive then
            pcall(function() inst:Destroy() end)
            dbg("WARN", "SESSION.TrackInst", "Destroyed instance added after Session became inactive")
            return nil
        end
        table.insert(Session.Instances, inst)
    end
    return inst
end

function Session.AddCleanup(fn)
    if type(fn) == "function" then
        if not Session.Alive then
            safeCall("SESSION.AddCleanup", fn)
            return
        end
        table.insert(Session.CleanupTasks, fn)
    end
end

local CFG = {
    AimbotEnabled    = false,
    AimbotFOV        = 90,
    AimbotRange      = 400,
    AimbotCondition  = "Always",
    AimbotMode       = "NearestCrosshair",
    AimbotHitPart    = "Head",
    AimbotMethod     = "SmoothCam",
    TeamCheck        = true,
    ShowFOVCircle    = true,
    AimbotSmoothness = 0.25,

    VisualEnabled    = true,
    LineESP          = true,
    NameESP          = true,
    HealthESP        = true,
    HighlightESP     = false,
    ESPRange         = 600,
    ColEnemy         = Color3.fromRGB(255, 68, 68),

    FPSBoost         = false,
    SpeedHack        = false,
    SpeedFactor      = 1.0,
    InfJump          = false,
    NoClip           = false,
}

local R = {
    BG          = Color3.fromRGB(13, 8, 8),
    BG3         = Color3.fromRGB(32, 20, 20),
    Sidebar     = Color3.fromRGB(17, 10, 10),
    Titlebar    = Color3.fromRGB(18, 10, 10),
    StatusBG    = Color3.fromRGB(15, 8, 8),
    Row         = Color3.fromRGB(26, 15, 15),
    Accent      = Color3.fromRGB(220, 30, 30),
    AccentHov   = Color3.fromRGB(255, 60, 60),
    AccentDim   = Color3.fromRGB(100, 12, 12),
    Border      = Color3.fromRGB(60, 18, 18),
    Text        = Color3.fromRGB(235, 225, 225),
    TextDim     = Color3.fromRGB(155, 135, 135),
    Off         = Color3.fromRGB(50, 35, 35),
    DropBG      = Color3.fromRGB(20, 10, 10),
}

local function GetRoot(c)
    if not c then return nil end
    return c:FindFirstChild("HumanoidRootPart") or c.PrimaryPart or c:FindFirstChildWhichIsA("BasePart")
end

local function GetHum(c)
    if not c then return nil end
    return c:FindFirstChildOfClass("Humanoid")
end

local function GetAimPart(char)
    if not char then return nil end
    return char:FindFirstChild(CFG.AimbotHitPart)
        or char:FindFirstChild("Head")
        or GetRoot(char)
end

local function IsTeammate(player)
    if not CFG.TeamCheck or not lp or not player then return false end
    local okLpTeam, lpTeam = pcall(function() return lp.Team end)
    local okPTeam, pTeam = pcall(function() return player.Team end)
    if okLpTeam and okPTeam and lpTeam ~= nil and pTeam ~= nil and lpTeam == pTeam then
        return true
    end
    return false
end

local function Alive(p)
    if not p or p == lp or IsTeammate(p) then return false end
    local c = p.Character
    local h = GetHum(c)
    return c ~= nil and h ~= nil and h.Health > 0
end

local function RefreshCameraRef()
    local ok, cur = pcall(function() return workspace.CurrentCamera end)
    if ok and cur then
        Camera = cur
    end
    return Camera
end

local function W2S(pos)
    local cam = RefreshCameraRef()
    if not cam or typeof(pos) ~= "Vector3" then return Vector2.zero, false end
    local ok, v, inView = pcall(function()
        return cam:WorldToViewportPoint(pos)
    end)
    if not ok or typeof(v) ~= "Vector3" then return Vector2.zero, false end
    return Vector2.new(v.X, v.Y), (inView == true) and v.Z > 0
end

local function ScreenSize()
    local cam = RefreshCameraRef()
    if cam then
        local ok, vp = pcall(function() return cam.ViewportSize end)
        if ok and typeof(vp) == "Vector2" and vp.X > 0 and vp.Y > 0 then
            return vp
        end
    end
    return Vector2.new(1280, 720)
end

local function ScreenCenter()
    local v = ScreenSize()
    return Vector2.new(v.X * 0.5, v.Y * 0.5)
end

local function IsPointerInput(inp)
    if not inp then return false end
    return inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch
end

local function IsMoveInput(inp)
    if not inp then return false end
    return inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType.Touch
end

for _, container in ipairs({ CoreGui, gethui and gethui(), lpgui }) do
    if container then
        local old = container:FindFirstChild("KryptonHub")
        if old then
            safeCall("GUI.CleanupOld", function() old:Destroy() end)
        end
    end
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "KryptonHub"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 999
Session.TrackInst(ScreenGui)

local function attachGui(sg)
    if safeCall("GUI.CoreGui", function() sg.Parent = CoreGui end) and sg.Parent then
        dbg("INFO", "GUI", "Attached to CoreGui")
        return true
    end
    if gethui and safeCall("GUI.gethui", function() sg.Parent = gethui() end) and sg.Parent then
        dbg("INFO", "GUI", "Attached to gethui")
        return true
    end
    if syn and syn.protect_gui then
        if safeCall("GUI.syn", function() syn.protect_gui(sg); sg.Parent = CoreGui end) and sg.Parent then
            dbg("INFO", "GUI", "Attached via syn.protect_gui")
            return true
        end
    end
    if lpgui and safeCall("GUI.PlayerGui", function() sg.Parent = lpgui end) and sg.Parent then
        dbg("INFO", "GUI", "Attached to PlayerGui")
        return true
    end
    dbg("FATAL", "GUI", "Failed to parent ScreenGui")
    return false
end

if not attachGui(ScreenGui) then
    Session.Destroy("AttachGuiFailed")
    return
end

local ESPContainer = Instance.new("Frame")
ESPContainer.Size = UDim2.new(1, 0, 1, 0)
ESPContainer.BackgroundTransparency = 1
ESPContainer.BorderSizePixel = 0
ESPContainer.ZIndex = 1
ESPContainer.Active = false
ESPContainer.Parent = ScreenGui

local pool = {}
local function GetOrMakeTag(player)
    if pool[player] then return pool[player] end
    local t = {}

    local bb = Instance.new("BillboardGui")
    bb.Name = "KESP_" .. player.Name
    bb.Size = UDim2.new(0, 130, 0, 44)
    bb.StudsOffset = Vector3.new(0, 3.2, 0)
    bb.AlwaysOnTop = true
    bb.ResetOnSpawn = false
    bb.Enabled = false
    t.billboard = bb

    local nl = Instance.new("TextLabel")
    nl.Size = UDim2.new(1, 0, 0, 16)
    nl.BackgroundTransparency = 1
    nl.Font = Enum.Font.GothamBold
    nl.TextSize = 13
    nl.TextColor3 = Color3.new(1, 1, 1)
    nl.TextStrokeColor3 = Color3.new(0, 0, 0)
    nl.TextStrokeTransparency = 0.25
    nl.Parent = bb
    t.nameLbl = nl

    local dl = Instance.new("TextLabel")
    dl.Size = UDim2.new(1, 0, 0, 13)
    dl.Position = UDim2.new(0, 0, 0, 16)
    dl.BackgroundTransparency = 1
    dl.Font = Enum.Font.Gotham
    dl.TextSize = 11
    dl.TextColor3 = Color3.fromRGB(220, 180, 180)
    dl.TextStrokeColor3 = Color3.new(0, 0, 0)
    dl.TextStrokeTransparency = 0.25
    dl.Parent = bb
    t.distLbl = dl

    local hpBg = Instance.new("Frame")
    hpBg.Size = UDim2.new(0.7, 0, 0, 5)
    hpBg.Position = UDim2.new(0.15, 0, 0, 32)
    hpBg.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
    hpBg.BorderSizePixel = 0
    hpBg.Parent = bb
    t.hpBg = hpBg

    local hpFill = Instance.new("Frame")
    hpFill.Size = UDim2.new(1, 0, 1, 0)
    hpFill.BackgroundColor3 = Color3.fromRGB(80, 220, 80)
    hpFill.BorderSizePixel = 0
    hpFill.Parent = hpBg
    t.hpFill = hpFill

    local hl = Instance.new("Highlight")
    hl.FillColor = CFG.ColEnemy
    hl.OutlineColor = Color3.fromRGB(255, 110, 110)
    hl.FillTransparency = 0.5
    hl.OutlineTransparency = 0
    hl.Enabled = false
    t.highlight = hl

    pool[player] = t
    return t
end

local function AttachESP(player)
    local t = GetOrMakeTag(player)
    local char = player.Character
    if not char then return end
    local head = char:FindFirstChild("Head") or GetRoot(char)
    if head and t.billboard and t.billboard.Parent ~= head then
        safeCall("ESP.AttachBB", function() t.billboard.Parent = head end)
    end
    if t.highlight then
        if t.highlight.Adornee ~= char then
            safeCall("ESP.AdorneeHL", function() t.highlight.Adornee = char end)
        end
        if t.highlight.Parent ~= char then
            safeCall("ESP.AttachHL", function() t.highlight.Parent = char end)
        end
    end
end

local function HideESP(player)
    local t = pool[player]
    if not t then return end
    if t.billboard and t.billboard.Parent then
        safeCall("ESP.HideBB", function() t.billboard.Enabled = false end)
    end
    if t.highlight and t.highlight.Parent then
        safeCall("ESP.HideHL", function() t.highlight.Enabled = false end)
    end
end

local function CleanESP(player)
    local t = pool[player]
    if not t then return end
    if t.billboard then safeCall("ESP.DestroyBB", function() t.billboard:Destroy() end) end
    if t.highlight then safeCall("ESP.DestroyHL", function() t.highlight:Destroy() end) end
    pool[player] = nil
end

local FOVFrame = Instance.new("Frame")
FOVFrame.AnchorPoint = Vector2.new(0.5, 0.5)
FOVFrame.BackgroundTransparency = 1
FOVFrame.BorderSizePixel = 0
FOVFrame.ZIndex = 5
FOVFrame.Active = false
FOVFrame.Parent = ScreenGui
Instance.new("UICorner", FOVFrame).CornerRadius = UDim.new(1, 0)

local FOVStroke = Instance.new("UIStroke")
FOVStroke.Color = Color3.fromRGB(220, 30, 30)
FOVStroke.Thickness = 1.5
FOVStroke.Parent = FOVFrame

local function UpdateFOVCircle()
    local px = CFG.AimbotFOV * 2
    FOVFrame.Size = UDim2.new(0, px, 0, px)
    FOVFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
    FOVFrame.Visible = CFG.ShowFOVCircle and CFG.AimbotEnabled
end

local linePool = {}
local function GetLine(player)
    if linePool[player] then return linePool[player] end
    local f = Instance.new("Frame")
    f.AnchorPoint = Vector2.new(0, 0.5)
    f.BackgroundColor3 = CFG.ColEnemy
    f.BorderSizePixel = 0
    f.ZIndex = 2
    f.Active = false
    f.Parent = ESPContainer
    linePool[player] = f
    return f
end

local function DrawLine(player, from, to)
    local f = GetLine(player)
    local dx, dy = to.X - from.X, to.Y - from.Y
    local len = math.sqrt(dx * dx + dy * dy)
    f.Position = UDim2.new(0, from.X, 0, from.Y)
    f.Size = UDim2.new(0, len, 0, 2)
    f.Rotation = math.deg(math.atan2(dy, dx))
    f.BackgroundColor3 = CFG.ColEnemy
    f.Visible = CFG.LineESP and CFG.VisualEnabled
end

local function HideLine(p)
    local f = linePool[p]
    if f and f.Parent then f.Visible = false end
end

local function CleanLine(p)
    local f = linePool[p]
    if f then
        safeCall("ESP.DestroyLine", function() f:Destroy() end)
        linePool[p] = nil
    end
end

Session.AddCleanup(function()
    for p in pairs(pool) do CleanESP(p) end
    for p in pairs(linePool) do CleanLine(p) end
end)

local function ShouldAim()
    if CFG.AimbotCondition == "Always" then return true end
    if CFG.AimbotCondition == "RightHold" then
        return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
    end
    return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
end

local function SelectTarget()
    Camera = workspace.CurrentCamera or Camera
    if not Camera then return nil, nil end
    local center = ScreenCenter()
    local camPos = Camera.CFrame.Position
    local bestPlayer, bestPart, bestScore = nil, nil, math.huge

    for _, p in ipairs(Players:GetPlayers()) do
        if Alive(p) then
            local part = GetAimPart(p.Character)
            local hum = GetHum(p.Character)
            if part and hum then
                local dist3D = (part.Position - camPos).Magnitude
                if dist3D <= CFG.AimbotRange then
                    local sp, inView = W2S(part.Position)
                    if inView then
                        local fovDist = (sp - center).Magnitude
                        if fovDist <= CFG.AimbotFOV then
                            local score = fovDist
                            if CFG.AimbotMode == "Weakest" then
                                score = hum.Health
                            elseif CFG.AimbotMode == "Nearest" then
                                score = dist3D
                            elseif CFG.AimbotMode == "Farthest" then
                                score = -dist3D
                            end
                            if score < bestScore then
                                bestScore = score
                                bestPlayer = p
                                bestPart = part
                            end
                        end
                    end
                end
            end
        end
    end
    return bestPlayer, bestPart
end

local function AimStep()
    if not CFG.AimbotEnabled or not ShouldAim() then return end
    local _, part = SelectTarget()
    if not part then return end

    Camera = workspace.CurrentCamera or Camera
    if not Camera then return end

    local alpha = math.clamp(CFG.AimbotSmoothness, 0.05, 1)
    if CFG.AimbotMethod == "MouseRel" and mousemoverel then
        local sp, inView = W2S(part.Position)
        if not inView then return end
        local delta = (sp - ScreenCenter()) * alpha
        if delta.Magnitude > 0.25 then
            safeCall("Aimbot.MouseRel", mousemoverel, delta.X, delta.Y)
        end
    else
        local targetCF = CFrame.lookAt(Camera.CFrame.Position, part.Position)
        Camera.CFrame = Camera.CFrame:Lerp(targetCF, alpha)
    end
end

local origLighting = nil
local savedEffects = {}
local savedAtmospheres = {}

local function CaptureOriginalGraphics()
    if origLighting ~= nil then return end
    origLighting = {
        GlobalShadows = Lighting.GlobalShadows,
        FogEnd = Lighting.FogEnd,
    }
    for _, v in ipairs(Lighting:GetChildren()) do
        if v:IsA("PostEffect") then
            savedEffects[v] = v.Enabled
        elseif v:IsA("Atmosphere") then
            savedAtmospheres[v] = v.Density
        end
    end
end

local function RestoreGraphics()
    if origLighting == nil then return end
    safeCall("Graphics.Restore", function()
        if Lighting then
            Lighting.GlobalShadows = origLighting.GlobalShadows
            Lighting.FogEnd = origLighting.FogEnd
        end
        for eff, wasEnabled in pairs(savedEffects) do
            if eff and eff.Parent then
                eff.Enabled = wasEnabled
            end
        end
        for atm, origDensity in pairs(savedAtmospheres) do
            if atm and atm.Parent then
                atm.Density = origDensity
            end
        end
    end)
    origLighting = nil
    table.clear(savedEffects)
    table.clear(savedAtmospheres)
end

local function ApplyGraphics()
    if CFG.FPSBoost then
        CaptureOriginalGraphics()
        safeCall("Graphics.ApplyBoost", function()
            Lighting.GlobalShadows = false
            for _, v in ipairs(Lighting:GetChildren()) do
                if v:IsA("PostEffect") then
                    if savedEffects[v] == nil then
                        savedEffects[v] = v.Enabled
                    end
                    v.Enabled = false
                elseif v:IsA("Atmosphere") then
                    if savedAtmospheres[v] == nil then
                        savedAtmospheres[v] = v.Density
                    end
                    v.Density = 0
                end
            end
        end)
    else
        RestoreGraphics()
    end
end

Session.AddCleanup(RestoreGraphics)

local origHumanoidState = {
    WalkSpeed = 16,
    JumpPower = 50,
    JumpHeight = 7.2,
    Captured = false,
}

local function CaptureHumanoidDefaults(hum)
    if not hum or origHumanoidState.Captured then return end
    origHumanoidState.WalkSpeed = hum.WalkSpeed > 0 and hum.WalkSpeed or 16
    origHumanoidState.JumpPower = hum.JumpPower > 0 and hum.JumpPower or 50
    origHumanoidState.JumpHeight = hum.JumpHeight > 0 and hum.JumpHeight or 7.2
    origHumanoidState.Captured = true
end

local function RestoreSpeed()
    local hum = GetHum(lp.Character)
    if not hum or not hum.Parent then return end
    safeCall("Speed.Restore", function()
        hum.WalkSpeed = origHumanoidState.WalkSpeed
        if hum.UseJumpPower then
            hum.JumpPower = origHumanoidState.JumpPower
        else
            hum.JumpHeight = origHumanoidState.JumpHeight
        end
    end)
end

local function ApplySpeed()
    local hum = GetHum(lp.Character)
    if not hum or not hum.Parent then return end
    CaptureHumanoidDefaults(hum)
    safeCall("Speed.Apply", function()
        if CFG.SpeedHack then
            hum.WalkSpeed = origHumanoidState.WalkSpeed * CFG.SpeedFactor
        else
            hum.WalkSpeed = origHumanoidState.WalkSpeed
        end
        if CFG.InfJump then
            if hum.UseJumpPower then
                hum.JumpPower = math.max(origHumanoidState.JumpPower, 75)
            else
                hum.JumpHeight = math.max(origHumanoidState.JumpHeight, 11)
            end
        else
            if hum.UseJumpPower then
                hum.JumpPower = origHumanoidState.JumpPower
            else
                hum.JumpHeight = origHumanoidState.JumpHeight
            end
        end
    end)
end

Session.AddCleanup(RestoreSpeed)

Session.TrackConn(UserInputService.JumpRequest:Connect(function()
    if not Session.Alive or not CFG.InfJump then return end
    local hum = GetHum(lp.Character)
    if hum and hum.Health > 0 then
        safeCall("InfJump.JumpRequest", function()
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end)
    end
end))

local function BindCharacter(char)
    if not char or not Session.Alive then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then
        local okWait, waited = safeCall("Char.WaitHumanoid", function()
            return char:WaitForChild("Humanoid", 10)
        end)
        if okWait then
            hum = waited
        end
    end
    if hum and Session.Alive and char.Parent then
        origHumanoidState.Captured = false
        CaptureHumanoidDefaults(hum)
        ApplySpeed()
    end
end

if lp.Character then
    task.spawn(BindCharacter, lp.Character)
end
Session.TrackConn(lp.CharacterAdded:Connect(BindCharacter))

local noClipConn = nil
local originalCollide = setmetatable({}, { __mode = "k" })

local function RestoreNoClip()
    if noClipConn then
        safeCall("NoClip.Disconnect", function() noClipConn:Disconnect() end)
        noClipConn = nil
    end
    for part, canCol in pairs(originalCollide) do
        if part and part.Parent and part:IsA("BasePart") then
            safeCall("NoClip.RestorePart", function()
                part.CanCollide = canCol
            end)
        end
    end
    table.clear(originalCollide)
end

local function ApplyNoClip()
    if noClipConn then
        safeCall("NoClip.ResetConn", function() noClipConn:Disconnect() end)
        noClipConn = nil
    end
    if not CFG.NoClip or not Session.Alive then
        RestoreNoClip()
        return
    end
    noClipConn = RunService.Stepped:Connect(function()
        if not Session.Alive or not CFG.NoClip then return end
        local c = lp and lp.Character
        if not c then return end
        for _, p in ipairs(c:GetDescendants()) do
            if p:IsA("BasePart") then
                if originalCollide[p] == nil then
                    originalCollide[p] = p.CanCollide
                end
                if p.CanCollide then
                    p.CanCollide = false
                end
            end
        end
    end)
    Session.TrackConn(noClipConn)
end

Session.AddCleanup(RestoreNoClip)

local OrbFrame = Instance.new("Frame")
OrbFrame.Size = UDim2.new(0, 138, 0, 44)
OrbFrame.Position = UDim2.new(0, 12, 0, 12)
OrbFrame.BackgroundColor3 = R.BG
OrbFrame.BorderSizePixel = 0
OrbFrame.ZIndex = 50
OrbFrame.Active = true
OrbFrame.Parent = ScreenGui
Instance.new("UICorner", OrbFrame).CornerRadius = UDim.new(1, 0)
Instance.new("UIStroke", OrbFrame).Color = R.Accent

local FpsLabel = Instance.new("TextLabel")
FpsLabel.Size = UDim2.new(1, -50, 0, 20)
FpsLabel.Position = UDim2.new(0, 46, 0, 5)
FpsLabel.BackgroundTransparency = 1
FpsLabel.Text = "60 fps"
FpsLabel.Font = Enum.Font.GothamBold
FpsLabel.TextSize = 14
FpsLabel.TextColor3 = Color3.fromRGB(80, 220, 80)
FpsLabel.TextXAlignment = Enum.TextXAlignment.Left
FpsLabel.ZIndex = 51
FpsLabel.Parent = OrbFrame

local SubLabel = Instance.new("TextLabel")
SubLabel.Size = UDim2.new(1, -50, 0, 14)
SubLabel.Position = UDim2.new(0, 46, 0, 24)
SubLabel.BackgroundTransparency = 1
SubLabel.Text = "Krypton Hub"
SubLabel.Font = Enum.Font.Gotham
SubLabel.TextSize = 10
SubLabel.TextColor3 = R.TextDim
SubLabel.TextXAlignment = Enum.TextXAlignment.Left
SubLabel.ZIndex = 51
SubLabel.Parent = OrbFrame

local LogoCircle = Instance.new("Frame")
LogoCircle.Size = UDim2.new(0, 38, 0, 38)
LogoCircle.Position = UDim2.new(0, 3, 0, 3)
LogoCircle.BackgroundColor3 = R.Accent
LogoCircle.BorderSizePixel = 0
LogoCircle.ZIndex = 51
LogoCircle.Parent = OrbFrame
Instance.new("UICorner", LogoCircle).CornerRadius = UDim.new(1, 0)

local KLogo = Instance.new("TextLabel")
KLogo.Size = UDim2.new(1, 0, 1, 0)
KLogo.BackgroundTransparency = 1
KLogo.Text = "K"
KLogo.Font = Enum.Font.GothamBold
KLogo.TextSize = 20
KLogo.TextColor3 = Color3.new(1, 1, 1)
KLogo.ZIndex = 52
KLogo.Parent = LogoCircle

local OrbBtn = Instance.new("TextButton")
OrbBtn.Size = UDim2.new(1, 0, 1, 0)
OrbBtn.BackgroundTransparency = 1
OrbBtn.Text = ""
OrbBtn.ZIndex = 55
OrbBtn.Parent = OrbFrame

local MenuFrame = Instance.new("Frame")
MenuFrame.Size = UDim2.new(0, 390, 0, 460)
MenuFrame.Position = UDim2.new(0, 12, 0, 64)
MenuFrame.BackgroundColor3 = R.BG
MenuFrame.BorderSizePixel = 0
MenuFrame.Visible = false
MenuFrame.ClipsDescendants = true
MenuFrame.ZIndex = 20
MenuFrame.Active = true
MenuFrame.Parent = ScreenGui
Instance.new("UICorner", MenuFrame).CornerRadius = UDim.new(0, 8)
Instance.new("UIStroke", MenuFrame).Color = R.Border

local TitleBar = Instance.new("Frame")
TitleBar.Size = UDim2.new(1, 0, 0, 32)
TitleBar.BackgroundColor3 = R.Titlebar
TitleBar.BorderSizePixel = 0
TitleBar.ZIndex = 21
TitleBar.Active = true
TitleBar.Parent = MenuFrame
Instance.new("UICorner", TitleBar).CornerRadius = UDim.new(0, 8)

local TitleText = Instance.new("TextLabel")
TitleText.Size = UDim2.new(1, -115, 1, 0)
TitleText.Position = UDim2.new(0, 12, 0, 0)
TitleText.BackgroundTransparency = 1
TitleText.Text = "✦ Krypton Hub v6.3"
TitleText.Font = Enum.Font.GothamBold
TitleText.TextSize = 12
TitleText.TextColor3 = R.Text
TitleText.TextXAlignment = Enum.TextXAlignment.Left
TitleText.ZIndex = 22
TitleText.Parent = TitleBar

local function MakeWinBtn(icon, posX, hCol)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, 30, 1, -6)
    b.Position = UDim2.new(1, posX, 0, 3)
    b.BackgroundTransparency = 1
    b.Text = icon
    b.Font = Enum.Font.GothamBold
    b.TextSize = 11
    b.TextColor3 = R.TextDim
    b.AutoButtonColor = false
    b.ZIndex = 25
    b.Parent = TitleBar
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
    Session.TrackConn(b.MouseEnter:Connect(function()
        if not Session.Alive then return end
        b.BackgroundTransparency = 0
        b.BackgroundColor3 = hCol
    end))
    Session.TrackConn(b.MouseLeave:Connect(function()
        if not Session.Alive then return end
        b.BackgroundTransparency = 1
    end))
    return b
end

local MinBtn   = MakeWinBtn("─", -100, R.BG3)
local CloseBtn = MakeWinBtn("✕", -68, R.BG3)
local KillBtn  = MakeWinBtn("⏻", -36, Color3.fromRGB(160, 20, 20))

local Sidebar = Instance.new("Frame")
Sidebar.Size = UDim2.new(0, 96, 1, -54)
Sidebar.Position = UDim2.new(0, 0, 0, 32)
Sidebar.BackgroundColor3 = R.Sidebar
Sidebar.BorderSizePixel = 0
Sidebar.ZIndex = 21
Sidebar.Parent = MenuFrame

local SideLayout = Instance.new("UIListLayout")
SideLayout.SortOrder = Enum.SortOrder.LayoutOrder
SideLayout.Padding = UDim.new(0, 2)
SideLayout.Parent = Sidebar

local SidePad = Instance.new("UIPadding")
SidePad.PaddingTop = UDim.new(0, 6)
SidePad.PaddingLeft = UDim.new(0, 4)
SidePad.PaddingRight = UDim.new(0, 4)
SidePad.Parent = Sidebar

local ContentFrame = Instance.new("ScrollingFrame")
ContentFrame.Size = UDim2.new(1, -96, 1, -54)
ContentFrame.Position = UDim2.new(0, 96, 0, 32)
ContentFrame.BackgroundColor3 = R.BG
ContentFrame.BorderSizePixel = 0
ContentFrame.ScrollBarThickness = 4
ContentFrame.ScrollBarImageColor3 = R.AccentDim
ContentFrame.CanvasSize = UDim2.new(0, 0, 0, 400)
ContentFrame.AutomaticCanvasSize = Enum.AutomaticSize.None
ContentFrame.ZIndex = 21
ContentFrame.Parent = MenuFrame

local StatusBar = Instance.new("Frame")
StatusBar.Size = UDim2.new(1, 0, 0, 22)
StatusBar.Position = UDim2.new(0, 0, 1, -22)
StatusBar.BackgroundColor3 = R.StatusBG
StatusBar.BorderSizePixel = 0
StatusBar.ZIndex = 22
StatusBar.Parent = MenuFrame

local StatusText = Instance.new("TextLabel")
StatusText.Size = UDim2.new(1, -10, 1, 0)
StatusText.Position = UDim2.new(0, 8, 0, 0)
StatusText.BackgroundTransparency = 1
StatusText.Text = "FPS: 60  |  ✓ Ready"
StatusText.Font = Enum.Font.Gotham
StatusText.TextSize = 10
StatusText.TextColor3 = R.TextDim
StatusText.TextXAlignment = Enum.TextXAlignment.Left
StatusText.ZIndex = 23
StatusText.Parent = StatusBar

local menuMinimized = false
local expandedHeight = 460
local activeSlider = nil
local activeDrag = nil
local tabs, activeTab = {}, nil
local closeActiveDropdown = nil

local function ClearTransientUIState()
    if closeActiveDropdown then
        closeActiveDropdown()
    end
    if activeSlider then
        activeSlider = nil
        if ContentFrame and ContentFrame.Parent then
            ContentFrame.ScrollingEnabled = true
        end
    end
    activeDrag = nil
end

Session.AddCleanup(ClearTransientUIState)

local function FitMenuToViewport()
    if not Session.Alive or not MenuFrame or not MenuFrame.Parent then return end
    local vp = ScreenSize()
    local maxW = math.max(290, math.min(390, vp.X - 24))
    local maxH = math.max(240, math.min(460, vp.Y - 80))
    expandedHeight = maxH
    local targetH = menuMinimized and 32 or expandedHeight
    MenuFrame.Size = UDim2.new(0, maxW, 0, targetH)

    local sideW = maxW < 330 and 78 or 96
    Sidebar.Size = UDim2.new(0, sideW, 1, -54)
    ContentFrame.Size = UDim2.new(1, -sideW, 1, -54)
    ContentFrame.Position = UDim2.new(0, sideW, 0, 32)

    local clampedX = math.clamp(MenuFrame.Position.X.Offset, 8, math.max(8, vp.X - maxW - 8))
    local clampedY = math.clamp(MenuFrame.Position.Y.Offset, 8, math.max(8, vp.Y - targetH - 8))
    MenuFrame.Position = UDim2.new(0, clampedX, 0, clampedY)

    local orbX = math.clamp(OrbFrame.Position.X.Offset, 8, math.max(8, vp.X - 146))
    local orbY = math.clamp(OrbFrame.Position.Y.Offset, 8, math.max(8, vp.Y - 52))
    OrbFrame.Position = UDim2.new(0, orbX, 0, orbY)
end

local function RefreshCanvas(tabFrame)
    task.defer(function()
        if not Session.Alive or not ContentFrame or not ContentFrame.Parent then return end
        if tabFrame and tabFrame.Parent and tabFrame.Visible then
            local lay = tabFrame:FindFirstChildOfClass("UIListLayout")
            local h = (lay and lay.AbsoluteContentSize.Y or 0) + 20
            ContentFrame.CanvasSize = UDim2.new(0, 0, 0, math.max(h, ContentFrame.AbsoluteSize.Y))
        end
    end)
end

local function MakeSideBtn(icon, label, order)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 52)
    btn.BackgroundColor3 = R.Sidebar
    btn.BorderSizePixel = 0
    btn.Text = ""
    btn.LayoutOrder = order
    btn.AutoButtonColor = false
    btn.ZIndex = 23
    btn.Parent = Sidebar
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)

    local ic = Instance.new("TextLabel")
    ic.Size = UDim2.new(1, 0, 0, 22)
    ic.Position = UDim2.new(0, 0, 0, 6)
    ic.BackgroundTransparency = 1
    ic.Text = icon
    ic.Font = Enum.Font.GothamBold
    ic.TextSize = 17
    ic.TextColor3 = R.TextDim
    ic.ZIndex = 24
    ic.Parent = btn

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -4, 0, 15)
    lbl.Position = UDim2.new(0, 2, 0, 30)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 10
    lbl.TextColor3 = R.TextDim
    lbl.ZIndex = 24
    lbl.Parent = btn
    return btn, ic, lbl
end

local function MakeTabFrame()
    local f = Instance.new("Frame")
    f.Size = UDim2.new(1, 0, 0, 600)
    f.BackgroundTransparency = 1
    f.Visible = false
    f.ZIndex = 22
    f.Parent = ContentFrame
    local lay = Instance.new("UIListLayout")
    lay.SortOrder = Enum.SortOrder.LayoutOrder
    lay.Padding = UDim.new(0, 4)
    lay.Parent = f
    Session.TrackConn(lay:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        if not Session.Alive then return end
        f.Size = UDim2.new(1, 0, 0, lay.AbsoluteContentSize.Y + 12)
        if f.Visible then
            RefreshCanvas(f)
        end
    end))
    return f
end

local function SwitchTab(name)
    if not Session.Alive or not tabs[name] then return end
    if closeActiveDropdown then
        closeActiveDropdown()
    end
    for n, t in pairs(tabs) do
        local active = (n == name)
        t.frame.Visible = active
        t.btn.BackgroundColor3 = active and R.BG3 or R.Sidebar
        local col = active and R.Accent or R.TextDim
        t.ic.TextColor3 = col
        t.lbl.TextColor3 = col
        if active then
            RefreshCanvas(t.frame)
        end
    end
    activeTab = name
    ContentFrame.CanvasPosition = Vector2.zero
end

local sep = Instance.new("Frame")
sep.Size = UDim2.new(1, -8, 0, 1)
sep.BackgroundColor3 = R.Border
sep.BorderSizePixel = 0
sep.LayoutOrder = 3
sep.Parent = Sidebar

for _, def in ipairs({
    { name = "aimbot",   icon = "⊕", label = "Aimbot",  order = 1 },
    { name = "visual",   icon = "◉", label = "ESP",     order = 2 },
    { name = "misc",     icon = "⚙", label = "Misc",    order = 4 },
    { name = "settings", icon = "≡", label = "Cài đặt", order = 5 },
}) do
    local frame = MakeTabFrame()
    local btn, ic, lbl = MakeSideBtn(def.icon, def.label, def.order)
    tabs[def.name] = { frame = frame, btn = btn, ic = ic, lbl = lbl }
    Session.TrackConn(btn.MouseButton1Click:Connect(function()
        if not Session.Alive then return end
        SwitchTab(def.name)
    end))
end

local function MakeHeader(parent, text, order)
    local wrap = Instance.new("Frame")
    wrap.Size = UDim2.new(1, 0, 0, 20)
    wrap.BackgroundTransparency = 1
    wrap.LayoutOrder = order
    wrap.ZIndex = 22
    wrap.Parent = parent

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -8, 1, 0)
    lbl.Position = UDim2.new(0, 6, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 10
    lbl.TextColor3 = R.Accent
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.ZIndex = 23
    lbl.Parent = wrap
end

local function MakeRow(parent, order)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -8, 0, 30)
    row.BackgroundColor3 = R.Row
    row.BorderSizePixel = 0
    row.LayoutOrder = order
    row.ZIndex = 23
    row.Parent = parent
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)

    local inner = Instance.new("Frame")
    inner.Name = "Inner"
    inner.Size = UDim2.new(1, -14, 1, 0)
    inner.Position = UDim2.new(0, 7, 0, 0)
    inner.BackgroundTransparency = 1
    inner.ZIndex = 24
    inner.Parent = row
    return inner
end

local function MakeRowLabel(inner, text)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.52, 0, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 11
    lbl.TextTruncate = Enum.TextTruncate.AtEnd
    lbl.TextColor3 = R.Text
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.ZIndex = 25
    lbl.Parent = inner
    return lbl
end

local toggleUpdaters = {}
local function MakeToggle(parent, labelText, key, order, callback)
    local inner = MakeRow(parent, order)
    MakeRowLabel(inner, labelText)

    local sw = Instance.new("TextButton")
    sw.Size = UDim2.new(0, 38, 0, 20)
    sw.Position = UDim2.new(1, -38, 0.5, -10)
    sw.Text = ""
    sw.AutoButtonColor = false
    sw.BorderSizePixel = 0
    sw.ZIndex = 26
    sw.Parent = inner
    Instance.new("UICorner", sw).CornerRadius = UDim.new(1, 0)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 14, 0, 14)
    knob.BackgroundColor3 = Color3.new(1, 1, 1)
    knob.BorderSizePixel = 0
    knob.ZIndex = 27
    knob.Parent = sw
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local function syncVisual(val)
        if not sw or not sw.Parent or not knob or not knob.Parent then return end
        sw.BackgroundColor3 = val and R.Accent or R.Off
        knob.Position = val and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7)
    end

    syncVisual(CFG[key])
    toggleUpdaters[key] = syncVisual

    Session.TrackConn(sw.MouseButton1Click:Connect(function()
        if not Session.Alive then return end
        local newVal = not CFG[key]
        CFG[key] = newVal
        syncVisual(newVal)
        if callback then
            safeCall("UI.Toggle." .. tostring(key), callback, newVal)
        end
    end))
    return sw
end

local function UpdateSliderFromX(s, posX)
    if not s or not s.track or not s.track.Parent then return end
    local w2 = s.track.AbsoluteSize.X
    if w2 <= 0 then return end
    local abs = s.track.AbsolutePosition.X
    local t2 = math.clamp((posX - abs) / w2, 0, 1)
    local val = math.round(s.min + t2 * (s.max - s.min))
    s.fill.Size = UDim2.new(t2, 0, 1, 0)
    s.thumb.Position = UDim2.new(t2, -7, 0.5, -7)
    s.valLbl.Text = tostring(val) .. s.suffix
    if s.cb then
        safeCall("UI.Slider", s.cb, val)
    end
end

Session.TrackConn(UserInputService.InputEnded:Connect(function(i)
    if not Session.Alive then return end
    if IsPointerInput(i) and activeSlider then
        activeSlider = nil
        if ContentFrame and ContentFrame.Parent then
            ContentFrame.ScrollingEnabled = true
        end
    end
end))

Session.TrackConn(UserInputService.InputChanged:Connect(function(i)
    if not Session.Alive then return end
    if activeSlider and IsMoveInput(i) then
        UpdateSliderFromX(activeSlider, i.Position.X)
    end
end))

local function MakeSlider(parent, labelText, min, max, initVal, suffix, order, callback)
    local inner = MakeRow(parent, order)
    MakeRowLabel(inner, labelText)

    local valLbl = Instance.new("TextLabel")
    valLbl.Size = UDim2.new(0, 44, 1, 0)
    valLbl.Position = UDim2.new(1, -44, 0, 0)
    valLbl.BackgroundTransparency = 1
    valLbl.Text = tostring(initVal) .. suffix
    valLbl.Font = Enum.Font.GothamBold
    valLbl.TextSize = 10
    valLbl.TextColor3 = R.Accent
    valLbl.TextXAlignment = Enum.TextXAlignment.Right
    valLbl.ZIndex = 26
    valLbl.Parent = inner

    local hitTrack = Instance.new("TextButton")
    hitTrack.Size = UDim2.new(0.32, 0, 1, 0)
    hitTrack.Position = UDim2.new(0.52, 0, 0, 0)
    hitTrack.BackgroundTransparency = 1
    hitTrack.Text = ""
    hitTrack.AutoButtonColor = false
    hitTrack.ZIndex = 26
    hitTrack.Parent = inner

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, 0, 0, 4)
    track.Position = UDim2.new(0, 0, 0.5, -2)
    track.BackgroundColor3 = R.BG3
    track.BorderSizePixel = 0
    track.ZIndex = 26
    track.Parent = hitTrack
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

    local ratio = math.clamp((initVal - min) / math.max(max - min, 1), 0, 1)
    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(ratio, 0, 1, 0)
    fill.BackgroundColor3 = R.Accent
    fill.BorderSizePixel = 0
    fill.ZIndex = 27
    fill.Parent = track
    Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

    local thumb = Instance.new("TextButton")
    thumb.Size = UDim2.new(0, 14, 0, 14)
    thumb.Position = UDim2.new(ratio, -7, 0.5, -7)
    thumb.BackgroundColor3 = Color3.new(1, 1, 1)
    thumb.Text = ""
    thumb.AutoButtonColor = false
    thumb.BorderSizePixel = 0
    thumb.ZIndex = 28
    thumb.Parent = track
    Instance.new("UICorner", thumb).CornerRadius = UDim.new(1, 0)

    local function beginDrag(inp)
        if not Session.Alive or not IsPointerInput(inp) then return end
        ContentFrame.ScrollingEnabled = false
        activeSlider = {
            track = track,
            fill = fill,
            thumb = thumb,
            valLbl = valLbl,
            min = min,
            max = max,
            suffix = suffix,
            cb = callback,
        }
        UpdateSliderFromX(activeSlider, inp.Position.X)
    end

    Session.TrackConn(hitTrack.InputBegan:Connect(beginDrag))
    Session.TrackConn(thumb.InputBegan:Connect(beginDrag))
end

local activeDropPanel = nil
local activeDropTrigger = nil

local function MakeDropdown(parent, labelText, options, initIdx, order, callback)
    local inner = MakeRow(parent, order)
    MakeRowLabel(inner, labelText)

    local safeInit = math.clamp(tonumber(initIdx) or 1, 1, math.max(#options, 1))
    local selBtn = Instance.new("TextButton")
    selBtn.Size = UDim2.new(0.46, 0, 1, -6)
    selBtn.Position = UDim2.new(0.54, 0, 0, 3)
    selBtn.BackgroundColor3 = R.BG3
    selBtn.Text = tostring(options[safeInit] or "") .. " ▾"
    selBtn.Font = Enum.Font.Gotham
    selBtn.TextSize = 10
    selBtn.TextTruncate = Enum.TextTruncate.AtEnd
    selBtn.TextColor3 = R.Text
    selBtn.BorderSizePixel = 0
    selBtn.AutoButtonColor = false
    selBtn.ZIndex = 26
    selBtn.Parent = inner
    Instance.new("UICorner", selBtn).CornerRadius = UDim.new(0, 3)

    local idx = safeInit
    local dropPanel = nil

    local function closePanel()
        local panelRef = dropPanel
        dropPanel = nil
        if activeDropPanel == panelRef then
            activeDropPanel = nil
            activeDropTrigger = nil
        end
        if closeActiveDropdown == closePanel then
            closeActiveDropdown = nil
        end
        if panelRef then
            safeCall("UI.Dropdown.Close", function() panelRef:Destroy() end)
        end
    end

    local function openPanel()
        if not Session.Alive or not ScreenGui or not ScreenGui.Parent then return end
        if closeActiveDropdown then
            closeActiveDropdown()
        end
        closeActiveDropdown = closePanel

        local panel = Instance.new("Frame")
        panel.BackgroundColor3 = R.DropBG
        panel.BorderSizePixel = 0
        panel.ZIndex = 70
        panel.Active = true
        panel.Parent = ScreenGui
        Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 4)
        Instance.new("UIStroke", panel).Color = R.Border

        dropPanel = panel
        activeDropPanel = panel
        activeDropTrigger = selBtn

        local lay = Instance.new("UIListLayout")
        lay.SortOrder = Enum.SortOrder.LayoutOrder
        lay.Parent = panel

        local vp = ScreenSize()
        local abs = selBtn.AbsolutePosition
        local sz = selBtn.AbsoluteSize
        local optCount = math.max(#options, 1)
        local maxAllowedH = math.max(48, vp.Y - 16)
        local totalH = math.min(optCount * 24, maxAllowedH)
        local posY = abs.Y + sz.Y + 2
        if posY + totalH > vp.Y - 8 then
            posY = math.max(8, abs.Y - totalH - 2)
        end
        posY = math.clamp(posY, 8, math.max(8, vp.Y - totalH - 8))
        local panelW = math.max(sz.X, 110)
        local posX = math.clamp(abs.X, 8, math.max(8, vp.X - panelW - 8))
        panel.Position = UDim2.new(0, posX, 0, posY)
        panel.Size = UDim2.new(0, panelW, 0, totalH)

        for i, opt in ipairs(options) do
            local item = Instance.new("TextButton")
            item.Size = UDim2.new(1, 0, 0, 24)
            item.LayoutOrder = i
            item.BackgroundColor3 = (i == idx) and R.BG3 or R.DropBG
            item.Text = opt
            item.Font = Enum.Font.Gotham
            item.TextSize = 10
            item.TextColor3 = (i == idx) and R.Accent or R.Text
            item.BorderSizePixel = 0
            item.AutoButtonColor = false
            item.ZIndex = 71
            item.Parent = panel
            Session.TrackConn(item.MouseButton1Click:Connect(function()
                if not Session.Alive then return end
                idx = i
                selBtn.Text = opt .. " ▾"
                closePanel()
                if callback then
                    safeCall("UI.Dropdown.Select", callback, i, opt)
                end
            end))
        end
    end

    Session.TrackConn(selBtn.MouseButton1Click:Connect(function()
        if not Session.Alive then return end
        if dropPanel then
            closePanel()
        else
            openPanel()
        end
    end))
end

Session.TrackConn(UserInputService.InputBegan:Connect(function(inp)
    if not Session.Alive or not IsPointerInput(inp) or not activeDropPanel then return end
    local pos = inp.Position
    local function inside(guiObj)
        if not guiObj or not guiObj.Parent then return false end
        local p = guiObj.AbsolutePosition
        local s = guiObj.AbsoluteSize
        return pos.X >= p.X and pos.X <= p.X + s.X and pos.Y >= p.Y and pos.Y <= p.Y + s.Y
    end
    if not inside(activeDropPanel) and not inside(activeDropTrigger) and closeActiveDropdown then
        closeActiveDropdown()
    end
end))

do
    local at = tabs["aimbot"].frame
    local o = 0
    local function n() o += 1; return o end
    MakeHeader(at, "AIMBOT", n())
    MakeToggle(at, "Bật Aimbot", "AimbotEnabled", n(), function()
        UpdateFOVCircle()
    end)
    MakeToggle(at, "Hiện vòng FOV", "ShowFOVCircle", n(), function()
        UpdateFOVCircle()
    end)
    MakeToggle(at, "Bỏ qua đồng đội", "TeamCheck", n())
    MakeHeader(at, "THÔNG SỐ", n())
    MakeSlider(at, "FOV", 15, 250, CFG.AimbotFOV, "°", n(), function(v)
        CFG.AimbotFOV = v
        UpdateFOVCircle()
    end)
    MakeSlider(at, "Tầm ngắm", 10, 1000, CFG.AimbotRange, "m", n(), function(v)
        CFG.AimbotRange = v
    end)
    MakeSlider(at, "Độ mượt", 5, 100, math.round(CFG.AimbotSmoothness * 100), "%", n(), function(v)
        CFG.AimbotSmoothness = v / 100
    end)
    MakeHeader(at, "CHẾ ĐỘ", n())
    MakeDropdown(at, "Cơ chế", { "Camera mượt", "Di chuột" }, 1, n(), function(i)
        CFG.AimbotMethod = (i == 2) and "MouseRel" or "SmoothCam"
    end)
    MakeDropdown(at, "Kích hoạt", { "Luôn bật", "Bắn (Chuột trái)", "Giữ chuột phải" }, 1, n(), function(i)
        CFG.AimbotCondition = ({ "Always", "OnShoot", "RightHold" })[i]
    end)
    MakeDropdown(at, "Ưu tiên", { "Gần tâm", "Máu thấp", "Gần nhất", "Xa nhất" }, 1, n(), function(i)
        CFG.AimbotMode = ({ "NearestCrosshair", "Weakest", "Nearest", "Farthest" })[i]
    end)
    MakeDropdown(at, "Bộ phận", { "Đầu", "Thân", "Chân trái", "Tay trái" }, 1, n(), function(i)
        CFG.AimbotHitPart = ({ "Head", "HumanoidRootPart", "LeftFoot", "LeftHand" })[i]
    end)
end

do
    local vt = tabs["visual"].frame
    local o = 0
    local function n() o += 1; return o end
    MakeHeader(vt, "ESP", n())
    MakeToggle(vt, "Bật ESP", "VisualEnabled", n())
    MakeSlider(vt, "Tầm ESP", 10, 1500, CFG.ESPRange, "m", n(), function(v)
        CFG.ESPRange = v
    end)
    MakeToggle(vt, "Đường kẻ", "LineESP", n())
    MakeToggle(vt, "Tên & khoảng cách", "NameESP", n())
    MakeToggle(vt, "Thanh máu", "HealthESP", n())
    MakeToggle(vt, "Highlight", "HighlightESP", n())
    MakeDropdown(vt, "Màu ESP", { "Đỏ", "Trắng", "Vàng", "Cam" }, 1, n(), function(i)
        CFG.ColEnemy = ({
            Color3.fromRGB(255, 68, 68),
            Color3.new(1, 1, 1),
            Color3.fromRGB(255, 220, 0),
            Color3.fromRGB(255, 140, 0),
        })[i]
    end)
end

do
    local mt = tabs["misc"].frame
    local o = 0
    local function n() o += 1; return o end
    MakeHeader(mt, "CHUYỂN ĐỘNG", n())
    MakeToggle(mt, "Speed Hack", "SpeedHack", n(), function()
        ApplySpeed()
    end)
    MakeSlider(mt, "Hệ số tốc độ", 10, 50, 10, "x", n(), function(v)
        CFG.SpeedFactor = v / 10
        ApplySpeed()
    end)
    MakeToggle(mt, "Nhảy vô hạn", "InfJump", n(), function()
        ApplySpeed()
    end)
    MakeToggle(mt, "No Clip", "NoClip", n(), function()
        ApplyNoClip()
    end)
    MakeHeader(mt, "HIỆU NĂNG", n())
    MakeToggle(mt, "FPS Boost", "FPSBoost", n(), function()
        ApplyGraphics()
    end)
end

do
    local st = tabs["settings"].frame
    local o = 0
    local function n() o += 1; return o end
    MakeHeader(st, "PHÍM TẮT", n())
    for _, kr in ipairs({
        { "Mở / đóng menu", "Insert" },
        { "Bật/tắt Aimbot", "F1" },
        { "Bật/tắt ESP", "F2" },
        { "Bật/tắt FPS Boost", "F3" },
    }) do
        local inner = MakeRow(st, n())
        MakeRowLabel(inner, kr[1])
        local chip = Instance.new("TextLabel")
        chip.Size = UDim2.new(0, 52, 1, -8)
        chip.Position = UDim2.new(1, -54, 0, 4)
        chip.BackgroundColor3 = R.AccentDim
        chip.Text = kr[2]
        chip.Font = Enum.Font.GothamBold
        chip.TextSize = 10
        chip.TextColor3 = R.AccentHov
        chip.BorderSizePixel = 0
        chip.ZIndex = 26
        chip.Parent = inner
        Instance.new("UICorner", chip).CornerRadius = UDim.new(0, 9)
    end
end

local menuOpen = false
local function ToggleMenu(open)
    if not Session.Alive or not MenuFrame or not MenuFrame.Parent then return end
    menuOpen = open
    if not open then
        ClearTransientUIState()
    end
    MenuFrame.Visible = open
    if open then
        FitMenuToViewport()
        SwitchTab(activeTab or "aimbot")
    end
end

local function SetMinimized(minState)
    if not Session.Alive or not MenuFrame or not MenuFrame.Parent then return end
    menuMinimized = minState
    if minState then
        ClearTransientUIState()
    end
    ContentFrame.Visible = not minState
    StatusBar.Visible = not minState
    Sidebar.Visible = not minState
    MinBtn.Text = minState and "□" or "─"
    MenuFrame.Size = UDim2.new(0, MenuFrame.Size.X.Offset, 0, minState and 32 or expandedHeight)
end

Session.TrackConn(OrbBtn.MouseButton1Click:Connect(function()
    if not Session.Alive then return end
    ToggleMenu(not menuOpen)
end))

Session.TrackConn(CloseBtn.MouseButton1Click:Connect(function()
    if not Session.Alive then return end
    ToggleMenu(false)
end))

Session.TrackConn(MinBtn.MouseButton1Click:Connect(function()
    if not Session.Alive then return end
    SetMinimized(not menuMinimized)
end))

local function StartDrag(targetFrame, inp)
    if not Session.Alive or not targetFrame or not IsPointerInput(inp) then return end
    if closeActiveDropdown then
        closeActiveDropdown()
    end
    activeDrag = {
        frame = targetFrame,
        startInput = inp.Position,
        startPos = targetFrame.Position,
    }
end

Session.TrackConn(TitleBar.InputBegan:Connect(function(i)
    StartDrag(MenuFrame, i)
end))

Session.TrackConn(OrbBtn.InputBegan:Connect(function(i)
    StartDrag(OrbFrame, i)
end))

Session.TrackConn(UserInputService.InputEnded:Connect(function(i)
    if not Session.Alive then return end
    if IsPointerInput(i) then
        activeDrag = nil
    end
end))

Session.TrackConn(UserInputService.InputChanged:Connect(function(i)
    if not Session.Alive then return end
    if activeDrag and IsMoveInput(i) then
        local f = activeDrag.frame
        if not f or not f.Parent then
            activeDrag = nil
            return
        end
        local vp = ScreenSize()
        local d = i.Position - activeDrag.startInput
        local maxX = math.max(8, vp.X - f.AbsoluteSize.X - 8)
        local maxY = math.max(8, vp.Y - f.AbsoluteSize.Y - 8)
        local nx = math.clamp(activeDrag.startPos.X.Offset + d.X, 8, maxX)
        local ny = math.clamp(activeDrag.startPos.Y.Offset + d.Y, 8, maxY)
        f.Position = UDim2.new(0, nx, 0, ny)
    end
end))

Session.TrackConn(UserInputService.InputBegan:Connect(function(i, gp)
    if gp or not Session.Alive then return end
    if i.KeyCode == Enum.KeyCode.Insert then
        ToggleMenu(not menuOpen)
    elseif i.KeyCode == Enum.KeyCode.F1 then
        CFG.AimbotEnabled = not CFG.AimbotEnabled
        if toggleUpdaters.AimbotEnabled then toggleUpdaters.AimbotEnabled(CFG.AimbotEnabled) end
        UpdateFOVCircle()
    elseif i.KeyCode == Enum.KeyCode.F2 then
        CFG.VisualEnabled = not CFG.VisualEnabled
        if toggleUpdaters.VisualEnabled then toggleUpdaters.VisualEnabled(CFG.VisualEnabled) end
    elseif i.KeyCode == Enum.KeyCode.F3 then
        CFG.FPSBoost = not CFG.FPSBoost
        if toggleUpdaters.FPSBoost then toggleUpdaters.FPSBoost(CFG.FPSBoost) end
        ApplyGraphics()
    end
end))

function Session.Destroy(reason)
    if Session.Destroying or (not Session.Alive and #Session.Connections == 0 and #Session.CleanupTasks == 0 and #Session.Instances == 0) then
        return
    end
    Session.Destroying = true
    Session.Alive = false
    dbg("INFO", "LIFECYCLE", "Stopping session: " .. tostring(reason or "Manual"))

    for i = #Session.Connections, 1, -1 do
        local c = Session.Connections[i]
        Session.Connections[i] = nil
        if c then
            safeCall("Cleanup.Conn", function()
                if type(c) == "table" and type(c.Disconnect) == "function" then
                    c:Disconnect()
                elseif typeof(c) == "RBXScriptConnection" then
                    c:Disconnect()
                elseif type(c.Disconnect) == "function" then
                    c:Disconnect()
                end
            end)
        end
    end

    while #Session.CleanupTasks > 0 do
        local fn = table.remove(Session.CleanupTasks)
        if type(fn) == "function" then
            safeCall("Cleanup.Task", fn)
        end
    end

    for i = #Session.Instances, 1, -1 do
        local inst = Session.Instances[i]
        Session.Instances[i] = nil
        if inst then
            safeCall("Cleanup.Inst", function()
                if typeof(inst) == "Instance" then
                    inst:Destroy()
                elseif type(inst.Destroy) == "function" then
                    inst:Destroy()
                end
            end)
        end
    end

    if rawget(_GENV, SESSION_KEY) == Session then
        rawset(_GENV, SESSION_KEY, nil)
    end

    Session.Destroying = false
    flushLogToFile(true)
end

Session.TrackConn(KillBtn.MouseButton1Click:Connect(function()
    Session.Destroy("UserClickedShutdown")
end))

rawset(_GENV, SESSION_KEY, Session)

local viewportConn = nil
local function BindViewportListener()
    if not Session.Alive then return end
    if viewportConn then
        pcall(function() viewportConn:Disconnect() end)
        viewportConn = nil
    end
    local cam = RefreshCameraRef()
    if cam then
        viewportConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
            if not Session.Alive then return end
            FitMenuToViewport()
        end)
        Session.TrackConn(viewportConn)
        FitMenuToViewport()
    end
end
BindViewportListener()
Session.TrackConn(workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(BindViewportListener))

safeCall("BOOT.InitUI", function()
    FitMenuToViewport()
    SwitchTab("aimbot")
    ToggleMenu(true)
    UpdateFOVCircle()
end)

local fpsSmooth = 60
local uiRefreshAccum = 0

Session.TrackConn(RunService.RenderStepped:Connect(function(dt)
    if not Session.Alive then return end

    if type(dt) == "number" and dt > 0 and dt < 1 then
        local instFps = 1 / dt
        fpsSmooth = fpsSmooth * 0.9 + instFps * 0.1
    end

    uiRefreshAccum += (type(dt) == "number" and dt > 0 and dt < 1) and dt or 0
    if uiRefreshAccum >= 0.35 then
        uiRefreshAccum = 0
        local displayFps = math.clamp(math.round(fpsSmooth), 1, 999)
        if FpsLabel and FpsLabel.Parent then
            FpsLabel.Text = tostring(displayFps) .. " fps"
            FpsLabel.TextColor3 = displayFps >= 55 and Color3.fromRGB(80, 220, 80)
                or displayFps >= 30 and Color3.fromRGB(220, 200, 60)
                or Color3.fromRGB(220, 80, 80)
        end
        if StatusText and StatusText.Parent then
            StatusText.Text = string.format(
                "FPS: %d  |  Aim: %s  |  ESP: %s",
                displayFps,
                CFG.AimbotEnabled and "ON" or "OFF",
                CFG.VisualEnabled and "ON" or "OFF"
            )
        end
        flushLogToFile(false)
    end

    AimStep()

    if not CFG.VisualEnabled then
        for p in pairs(pool) do
            HideESP(p)
            HideLine(p)
        end
        return
    end

    local localRoot = GetRoot(lp.Character)
    local refPos = localRoot and localRoot.Position or (Camera and Camera.CFrame.Position) or Vector3.zero
    local vp = ScreenSize()
    local lineTop = Vector2.new(vp.X * 0.5, 0)

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= lp and not IsTeammate(player) then
            local char = player.Character
            local root = GetRoot(char)
            local hum = GetHum(char)
            if not char or not root or not hum or hum.Health <= 0 then
                HideESP(player)
                HideLine(player)
            else
                local dist = (root.Position - refPos).Magnitude
                if dist > CFG.ESPRange then
                    HideESP(player)
                    HideLine(player)
                else
                    local sp, inView = W2S(root.Position)
                    if not inView then
                        HideESP(player)
                        HideLine(player)
                    else
                        AttachESP(player)
                        local t = pool[player]
                        if t and t.billboard and t.nameLbl and t.distLbl and t.hpBg and t.hpFill and t.highlight then
                            t.billboard.Enabled = CFG.NameESP or CFG.HealthESP
                            t.nameLbl.Visible = CFG.NameESP
                            t.distLbl.Visible = CFG.NameESP
                            if CFG.NameESP then
                                t.nameLbl.Text = player.DisplayName
                                t.distLbl.Text = "[" .. math.floor(dist) .. "m]"
                            end
                            t.hpBg.Visible = CFG.HealthESP
                            if CFG.HealthESP then
                                local ratio = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
                                t.hpFill.Size = UDim2.new(ratio, 0, 1, 0)
                                t.hpFill.BackgroundColor3 = ratio > 0.5 and Color3.fromRGB(80, 220, 80)
                                    or ratio > 0.25 and Color3.fromRGB(230, 190, 40)
                                    or Color3.fromRGB(230, 60, 60)
                            end
                            t.highlight.Enabled = CFG.HighlightESP
                            t.highlight.FillColor = CFG.ColEnemy
                            if CFG.LineESP then
                                DrawLine(player, lineTop, sp)
                            else
                                HideLine(player)
                            end
                        end
                    end
                end
            end
        else
            HideESP(player)
            HideLine(player)
        end
    end

    for p in pairs(pool) do
        if not p or not p.Parent then
            CleanESP(p)
            CleanLine(p)
        end
    end
end))

Session.TrackConn(Players.PlayerRemoving:Connect(function(p)
    CleanESP(p)
    CleanLine(p)
end))

dbg("INFO", "BOOT", "KryptonHub v6.3 initialized (" .. (identifyexecutor and identifyexecutor() or "unknown") .. ")")
flushLogToFile(true)
