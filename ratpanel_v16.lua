-- language: Lua (Luau), file: ratpanel_v20.lua
-- runtime: executor interno, Blox Fruits
-- *Detecta Soru por 4 caminhos ao mesmo tempo:*
--  1) BoundActionSoru: qualquer mudança de atributo ou texto em descendentes
--  2) LocalScript "Soru" no Character: hook em Enabled/GetPropertyChangedSignal
--  3) CFrame jump no HumanoidRootPart com limiar BAIXO (3 studs)
--  4) CommF_ InvokeServer/FireServer com args "soru"/"flash"
-- *Print [SoruDetect] diz qual caminho pegou — debug no console.*
-- *Mantém: slots R→X/Z, Super Jump G, Soul Guitar M1, Z Boost Deus Humano.*

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

if _G.RATPANEL_CLEANUP then pcall(_G.RATPANEL_CLEANUP) end
local cleanupFns = {}
local function addCleanup(fn) table.insert(cleanupFns, fn) end
_G.RATPANEL_CLEANUP = function()
    for i = #cleanupFns, 1, -1 do
        pcall(cleanupFns[i])
        cleanupFns[i] = nil
    end
end

local LP = Players.LocalPlayer

local toggles = {
    SuperJumpG = true,
    SoulGuitarSpeed = true,
    ZBoost = true,
}
local cfg = {
    jumpPower = 500,
    restoreDelay = 0.5,
    guitarSpeed = 260,
    guitarDuration = 0.40,
    guitarCooldown = 0.06,
    zBoostSpeed = 500,
    zBoostDuration = 0.55,
    zBoostCooldown = 0.15,
    zBoostUpBias = 0.15,
    soruWindow = 0.40,
    soruRetry = 0.08,
    skillGap = 0.12,
    cframeJumpThreshold = 3,   -- bem baixo: qualquer teleporte mínimo
}

local slots = {
    [1] = { name = "Slot 1 · mouse4 / F1", key = Enum.KeyCode.X, enabled = false, keyLabel = nil },
    [2] = { name = "Slot 2 · mouse5 / F2", key = Enum.KeyCode.Z, enabled = false, keyLabel = nil },
}

local DEBUG = true

-- ===== UI =====
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "RatPanel"
screenGui.ResetOnSpawn = false
screenGui.Parent = LP:WaitForChild("PlayerGui")
local old = LP.PlayerGui:FindFirstChild("RatPanel")
if old and old ~= screenGui then old:Destroy() end

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, 340, 0, 510)
frame.Position = UDim2.new(0, 20, 0, 80)
frame.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
frame.BorderSizePixel = 0
frame.Active = true
frame.Parent = screenGui

local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, 28)
titleBar.BackgroundColor3 = Color3.fromRGB(30, 30, 36)
titleBar.BorderSizePixel = 0
titleBar.Active = true
titleBar.Parent = frame

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -28, 1, 0)
title.BackgroundTransparency = 1
title.Text = "  ratman4080 panel v20"
title.TextColor3 = Color3.fromRGB(230, 230, 230)
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = titleBar

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 28, 0, 28)
closeBtn.Position = UDim2.new(1, -28, 0, 0)
closeBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 46)
closeBtn.BorderSizePixel = 0
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(230, 230, 230)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 14
closeBtn.Parent = titleBar
closeBtn.MouseButton1Click:Connect(function() frame.Visible = false end)

local dragging = false
local dragStart, startPos
titleBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = input.Position
        startPos = frame.Position
    end
end)
local dragConn = UserInputService.InputChanged:Connect(function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - dragStart
        frame.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end)
addCleanup(function() dragConn:Disconnect() end)
local endConn = UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
end)
addCleanup(function() endConn:Disconnect() end)

local function styleToggle(btn, on)
    btn.Text = on and "ON" or "OFF"
    btn.BackgroundColor3 = on and Color3.fromRGB(40, 140, 80) or Color3.fromRGB(50, 50, 56)
end

local function makeToggle(parent, labelText, key, yPos)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -16, 0, 26)
    row.Position = UDim2.new(0, 8, 0, yPos)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0, 220, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = labelText
    lbl.TextColor3 = Color3.fromRGB(210, 210, 210)
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 56, 0, 20)
    btn.Position = UDim2.new(1, -56, 0, 2)
    btn.BorderSizePixel = 0
    btn.TextColor3 = Color3.fromRGB(200, 200, 200)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 11
    btn.Parent = row
    styleToggle(btn, toggles[key])

    btn.MouseButton1Click:Connect(function()
        toggles[key] = not toggles[key]
        styleToggle(btn, toggles[key])
    end)
end

local capturingSlot = nil
local capturingBtn = nil

local function makeSlot(parent, slotIndex, yPos)
    local slot = slots[slotIndex]
    local headerRow = Instance.new("Frame")
    headerRow.Size = UDim2.new(1, -16, 0, 24)
    headerRow.Position = UDim2.new(0, 8, 0, yPos)
    headerRow.BackgroundTransparency = 1
    headerRow.Parent = parent

    local nameLbl = Instance.new("TextLabel")
    nameLbl.Size = UDim2.new(0, 200, 1, 0)
    nameLbl.BackgroundTransparency = 1
    nameLbl.Text = slot.name
    nameLbl.TextColor3 = Color3.fromRGB(210, 210, 210)
    nameLbl.Font = Enum.Font.Gotham
    nameLbl.TextSize = 12
    nameLbl.TextXAlignment = Enum.TextXAlignment.Left
    nameLbl.Parent = headerRow

    local toggleBtn = Instance.new("TextButton")
    toggleBtn.Size = UDim2.new(0, 56, 0, 20)
    toggleBtn.Position = UDim2.new(1, -56, 0, 2)
    toggleBtn.BorderSizePixel = 0
    toggleBtn.TextColor3 = Color3.fromRGB(200, 200, 200)
    toggleBtn.Font = Enum.Font.GothamBold
    toggleBtn.TextSize = 11
    toggleBtn.Parent = headerRow
    styleToggle(toggleBtn, slot.enabled)
    toggleBtn.MouseButton1Click:Connect(function()
        slot.enabled = not slot.enabled
        styleToggle(toggleBtn, slot.enabled)
    end)

    local keyRow = Instance.new("Frame")
    keyRow.Size = UDim2.new(1, -16, 0, 26)
    keyRow.Position = UDim2.new(0, 8, 0, yPos + 26)
    keyRow.BackgroundTransparency = 1
    keyRow.Parent = parent

    local keyLbl = Instance.new("TextLabel")
    keyLbl.Size = UDim2.new(0, 200, 1, 0)
    keyLbl.BackgroundTransparency = 1
    keyLbl.Text = "tecla: " .. slot.key.Name
    keyLbl.TextColor3 = Color3.fromRGB(180, 180, 180)
    keyLbl.Font = Enum.Font.Gotham
    keyLbl.TextSize = 12
    keyLbl.TextXAlignment = Enum.TextXAlignment.Left
    keyLbl.Parent = keyRow
    slot.keyLabel = keyLbl

    local capBtn = Instance.new("TextButton")
    capBtn.Size = UDim2.new(0, 80, 0, 22)
    capBtn.Position = UDim2.new(1, -80, 0, 2)
    capBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 80)
    capBtn.BorderSizePixel = 0
    capBtn.Text = "Alterar"
    capBtn.TextColor3 = Color3.fromRGB(210, 210, 210)
    capBtn.Font = Enum.Font.GothamBold
    capBtn.TextSize = 11
    capBtn.Parent = keyRow

    capBtn.MouseButton1Click:Connect(function()
        capturingSlot = slot
        capturingBtn = capBtn
        capBtn.Text = "Aperte..."
        capBtn.BackgroundColor3 = Color3.fromRGB(140, 100, 40)
    end)
end

makeSlot(frame, 1, 36)
makeSlot(frame, 2, 96)
makeToggle(frame, "Super Jump (G)", "SuperJumpG", 156)
makeToggle(frame, "Soul Guitar M1 Speed", "SoulGuitarSpeed", 186)
makeToggle(frame, "God Human Z Boost", "ZBoost", 216)

local function makeSlider(parent, label, minV, maxV, defV, yPos, onChange)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -16, 0, 44)
    row.Position = UDim2.new(0, 8, 0, yPos)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 0, 16)
    lbl.BackgroundTransparency = 1
    lbl.Text = label .. ": " .. defV
    lbl.TextColor3 = Color3.fromRGB(210, 210, 210)
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local bar = Instance.new("Frame")
    bar.Size = UDim2.new(1, 0, 0, 10)
    bar.Position = UDim2.new(0, 0, 0, 22)
    bar.BackgroundColor3 = Color3.fromRGB(40, 40, 46)
    bar.BorderSizePixel = 0
    bar.Parent = row

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new((defV - minV) / (maxV - minV), 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(70, 140, 220)
    fill.BorderSizePixel = 0
    fill.Parent = bar

    local hit = Instance.new("TextButton")
    hit.Size = UDim2.new(1, 0, 1, 0)
    hit.BackgroundTransparency = 1
    hit.Text = ""
    hit.Parent = bar

    local d = false
    local function setFromX(mouseX)
        local abs = bar.AbsolutePosition.X
        local width = bar.AbsoluteSize.X
        local pct = math.clamp((mouseX - abs) / width, 0, 1)
        local value = math.floor(minV + (maxV - minV) * pct)
        fill.Size = UDim2.new(pct, 0, 1, 0)
        lbl.Text = label .. ": " .. value
        onChange(value)
    end

    hit.MouseButton1Down:Connect(function()
        d = true
        setFromX(UserInputService:GetMouseLocation().X)
    end)
    local endC = UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then d = false end
    end)
    addCleanup(function() endC:Disconnect() end)
    local chC = UserInputService.InputChanged:Connect(function(input)
        if d and input.UserInputType == Enum.UserInputType.MouseMovement then
            setFromX(input.Position.X)
        end
    end)
    addCleanup(function() chC:Disconnect() end)
end

makeSlider(frame, "JumpPower máx", 200, 900, cfg.jumpPower, 246, function(v) cfg.jumpPower = v end)
makeSlider(frame, "Guitar Speed", 60, 500, cfg.guitarSpeed, 292, function(v) cfg.guitarSpeed = v end)
makeSlider(frame, "Z Boost Speed", 60, 900, cfg.zBoostSpeed, 338, function(v) cfg.zBoostSpeed = v end)

local lastInputLabel = Instance.new("TextLabel")
lastInputLabel.Size = UDim2.new(1, -16, 0, 18)
lastInputLabel.Position = UDim2.new(0, 8, 0, 386)
lastInputLabel.BackgroundTransparency = 1
lastInputLabel.Text = "último botão: --"
lastInputLabel.TextColor3 = Color3.fromRGB(170, 170, 170)
lastInputLabel.Font = Enum.Font.Gotham
lastInputLabel.TextSize = 11
lastInputLabel.TextXAlignment = Enum.TextXAlignment.Left
lastInputLabel.Parent = frame

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -16, 0, 56)
statusLabel.Position = UDim2.new(0, 8, 0, 406)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Soru: multi-detector (HUD/Char/CFrame/CommF)"
statusLabel.TextColor3 = Color3.fromRGB(150, 150, 150)
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 11
statusLabel.TextWrapped = true
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Parent = frame

-- ===== SORU DETECTORS =====
local awaitingSoru = false
local soruTriggered = false
local soruWindowEnd = 0
local soruReason = ""

local function onSoruFire(reason)
    if not awaitingSoru then return end
    if tick() > soruWindowEnd then return end
    if soruTriggered then return end
    soruTriggered = true
    soruReason = reason
    if DEBUG then print("[SoruDetect] pegou via: " .. reason) end
    statusLabel.Text = "Soru OK (" .. reason .. ")"
    statusLabel.TextColor3 = Color3.fromRGB(90, 200, 120)
end

-- 1) HUD BoundActionSoru: qualquer mudança em qualquer descendente
local function attachHudListeners()
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then return end
    local main = pg:FindFirstChild("Main")
    local bottom = main and main:FindFirstChild("BottomHUDList")
    local ucb = bottom and bottom:FindFirstChild("UniversalContextButtons")
    local soruBtn = ucb and ucb:FindFirstChild("BoundActionSoru")
    if not soruBtn then return end

    for _, desc in ipairs(soruBtn:GetDescendants()) do
        if desc:IsA("TextLabel") then
            local c = desc:GetPropertyChangedSignal("Text"):Connect(function()
                onSoruFire("HUD-Text:" .. desc.Text)
            end)
            addCleanup(function() c:Disconnect() end)
        end
        if desc:IsA("ImageLabel") then
            local c = desc:GetPropertyChangedSignal("Image"):Connect(function()
                onSoruFire("HUD-Image")
            end)
            addCleanup(function() c:Disconnect() end)
        end
    end

    for _, attr in ipairs({"Selected", "Activated", "Cooldown", "Active", "Pressed", "Value"}) do
        local ok, sig = pcall(function() return soruBtn:GetAttributeChangedSignal(attr) end)
        if ok and sig then
            local c = sig:Connect(function()
                onSoruFire("HUD-Attr:" .. attr .. "=" .. tostring(soruBtn:GetAttribute(attr)))
            end)
            addCleanup(function() c:Disconnect() end)
        end
    end

    local visC = soruBtn:GetPropertyChangedSignal("Visible"):Connect(function()
        onSoruFire("HUD-Visible")
    end)
    addCleanup(function() visC:Disconnect() end)
end

-- 2) LocalScript "Soru" no Character
local function attachCharSoruScript()
    local char = LP.Character
    if not char then return end
    for _, d in ipairs(char:GetDescendants()) do
        if d.Name == "Soru" and d:IsA("LocalScript") then
            if DEBUG then print("[SoruDetect] LocalScript Soru encontrado no Character") end
            local ok = pcall(function()
                d.Enabled = not d.Enabled
                d.Enabled = true
            end)
            -- tenta também onChange se existir
            local c = d.Changed:Connect(function(prop)
                if prop == "Enabled" then onSoruFire("Char-ScriptEnabled") end
            end)
            addCleanup(function() c:Disconnect() end)
        end
    end
end

-- 3) CFrame jump no HRP com limiar baixo
local cframeConn = nil
local cframeLastPos = nil

local function attachCFrameDetector()
    if cframeConn then
        pcall(function() cframeConn:Disconnect() end)
        cframeConn = nil
    end
    local char = LP.Character
    if not char then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    cframeLastPos = hrp.Position
    cframeConn = hrp:GetPropertyChangedSignal("CFrame"):Connect(function()
        local c2 = LP.Character
        local r2 = c2 and c2:FindFirstChild("HumanoidRootPart")
        if not r2 then return end
        local posNow = r2.Position
        if cframeLastPos then
            local jump = (posNow - cframeLastPos).Magnitude
            if jump >= cfg.cframeJumpThreshold then
                onSoruFire("CFrameJump:" .. math.floor(jump))
            end
        end
        cframeLastPos = posNow
    end)
    addCleanup(function()
        if cframeConn then pcall(function() cframeConn:Disconnect() end) end
    end)
end

-- 4) CommF hook
local commF = ReplicatedStorage:FindFirstChild("CommF_")
    or ReplicatedStorage:FindFirstChild("CommF")
    or (ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("CommF_"))

local function attachCommFHook()
    if not commF then return end
    if not (hookmetamethod and newcclosure and getrawmetatable) then return end
    pcall(function()
        local mt = getrawmetatable(game)
        setreadonly(mt, false)
        local old
        old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
            local method = getnamecallmethod()
            if self == commF and (method == "InvokeServer" or method == "FireServer") then
                local args = {...}
                for _, a in ipairs(args) do
                    if type(a) == "string" then
                        local low = string.lower(a)
                        if low:find("soru") or low:find("flash") or low:find("shave") or low:find("dash") then
                            onSoruFire("CommF:" .. a)
                            break
                        end
                    end
                end
            end
            return old(self, ...)
        end))
        setreadonly(mt, true)
    end)
end

-- reattach quando personagem mudar
local charAddConn = LP.CharacterAdded:Connect(function()
    task.wait(0.5)
    attachCharSoruScript()
    attachCFrameDetector()
end)
addCleanup(function() charAddConn:Disconnect() end)

attachHudListeners()
attachCharSoruScript()
attachCFrameDetector()
attachCommFHook()

-- reattacha HUD se reconstruir
task.spawn(function()
    while true do
        task.wait(3)
        attachHudListeners()
    end
end)

-- ===== Boosts =====
local lastGuitarPush = 0
local guitarBoostUntil = 0
local guitarDir = Vector3.zero
local lastZBoost = 0
local zBoostUntil = 0
local zDir = Vector3.zero

local function equippedToolName()
    local char = LP.Character
    if not char then return nil end
    local tool = char:FindFirstChildOfClass("Tool")
    if not tool then return nil end
    return tool.Name
end

local function hasSoulGuitarEquipped()
    local nm = equippedToolName()
    if not nm then return false end
    local low = string.lower(nm)
    return string.find(low, "guitar", 1, true) ~= nil or string.find(low, "soul", 1, true) ~= nil
end

local function isFightingStyleActive()
    local nm = equippedToolName()
    if nm == nil then return true end
    local low = string.lower(nm)
    for _, hint in ipairs({"god","human","deus","humano","super","fist","combat","fighting","punho","roku"}) do
        if string.find(low, hint, 1, true) then return true end
    end
    return false
end

local function tapKey(keyCode, hold)
    hold = hold or 0.01
    if not VirtualInputManager then return end
    pcall(function() VirtualInputManager:SendKeyEvent(true, keyCode, false, game) end)
    task.wait(hold)
    pcall(function() VirtualInputManager:SendKeyEvent(false, keyCode, false, game) end)
end

local function comboLoop(slot, getHeld)
    task.spawn(function()
        while getHeld() do
            awaitingSoru = true
            soruTriggered = false
            soruReason = ""
            soruWindowEnd = tick() + cfg.soruWindow

            tapKey(Enum.KeyCode.R, 0.01)
            statusLabel.Text = "R enviado — aguardando Soru..."
            statusLabel.TextColor3 = Color3.fromRGB(220, 200, 100)

            local deadline = tick() + cfg.soruWindow
            while tick() < deadline and not soruTriggered do
                task.wait(0.01)
            end
            awaitingSoru = false

            if soruTriggered then
                statusLabel.Text = "Soru OK (" .. soruReason .. ") → " .. slot.key.Name
                statusLabel.TextColor3 = Color3.fromRGB(90, 200, 120)
                tapKey(slot.key, 0.01)
                task.wait(cfg.skillGap)
            else
                statusLabel.Text = "Soru não saiu — sem skill"
                statusLabel.TextColor3 = Color3.fromRGB(200, 100, 100)
                task.wait(cfg.soruRetry)
            end
        end
        awaitingSoru = false
    end)
end

local function startGuitarBoost()
    local cam = Workspace.CurrentCamera
    if not cam then return end
    local look = cam.CFrame.LookVector
    local flat = Vector3.new(look.X, 0, look.Z)
    if flat.Magnitude < 0.001 then return end
    guitarDir = flat.Unit
    guitarBoostUntil = tick() + cfg.guitarDuration
end

local function tryGuitarBoost()
    if not toggles.SoulGuitarSpeed then return end
    if not hasSoulGuitarEquipped() then return end
    local now = tick()
    if now - lastGuitarPush < cfg.guitarCooldown then return end
    lastGuitarPush = now
    startGuitarBoost()
end

local function startZBoost()
    local cam = Workspace.CurrentCamera
    if not cam then return end
    local look = cam.CFrame.LookVector
    local flat = Vector3.new(look.X, 0, look.Z)
    if flat.Magnitude < 0.001 then return end
    flat = flat.Unit
    local up = math.clamp(look.Y, 0, 1) * cfg.zBoostUpBias
    zDir = Vector3.new(flat.X, up, flat.Z)
    zBoostUntil = tick() + cfg.zBoostDuration
end

local function tryZBoost()
    if not toggles.ZBoost then return end
    if not isFightingStyleActive() then return end
    local char = LP.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return end
    local now = tick()
    if now - lastZBoost < cfg.zBoostCooldown then return end
    lastZBoost = now
    startZBoost()
    statusLabel.Text = "Z → boost " .. cfg.zBoostSpeed
    statusLabel.TextColor3 = Color3.fromRGB(90, 200, 120)
end

local hb = RunService.Heartbeat:Connect(function()
    local now = tick()
    local char = LP.Character
    if not char then return end
    local hrpRaw = char:FindFirstChild("HumanoidRootPart")
    if not hrpRaw then return end
    local hrp = hrpRaw :: BasePart

    if now < guitarBoostUntil then
        local cur = Vector3.zero
        pcall(function() cur = hrp.AssemblyLinearVelocity end)
        local s = cfg.guitarSpeed
        pcall(function()
            hrp.AssemblyLinearVelocity = Vector3.new(guitarDir.X * s, cur.Y, guitarDir.Z * s)
        end)
    end

    if now < zBoostUntil then
        local cur = Vector3.zero
        pcall(function() cur = hrp.AssemblyLinearVelocity end)
        local s = cfg.zBoostSpeed
        pcall(function()
            local vy = zDir.Y * s + math.max(cur.Y, 0)
            hrp.AssemblyLinearVelocity = Vector3.new(zDir.X * s, vy, zDir.Z * s)
        end)
    end
end)
addCleanup(function() hb:Disconnect() end)

-- ===== Input =====
local heldSlot1 = false
local heldSlot2 = false
local lastTrigger = 0

local function isBtn4(i)
    local uit = tostring(i.UserInputType.Name)
    local kc = tostring(i.KeyCode.Name)
    return uit == "MouseButton4" or uit == "XButton1" or kc == "MouseButton4" or kc == "XButton1"
end
local function isBtn5(i)
    local uit = tostring(i.UserInputType.Name)
    local kc = tostring(i.KeyCode.Name)
    return uit == "MouseButton5" or uit == "XButton2" or kc == "MouseButton5" or kc == "XButton2"
end

local inputConn = UserInputService.InputBegan:Connect(function(input, gp)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        tryGuitarBoost()
        return
    end

    if input.KeyCode == Enum.KeyCode.Z then
        tryZBoost()
    end

    if gp then return end

    if capturingSlot then
        if input.UserInputType == Enum.UserInputType.Keyboard then
            local kc = input.KeyCode
            if kc == Enum.KeyCode.LeftShift or kc == Enum.KeyCode.RightShift
            or kc == Enum.KeyCode.LeftControl or kc == Enum.KeyCode.RightControl
            or kc == Enum.KeyCode.LeftAlt or kc == Enum.KeyCode.RightAlt then
                return
            end
            capturingSlot.key = kc
            if capturingSlot.keyLabel then capturingSlot.keyLabel.Text = "tecla: " .. kc.Name end
            if capturingBtn then
                capturingBtn.Text = "Alterar"
                capturingBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 80)
            end
            capturingSlot = nil
            capturingBtn = nil
            return
        end
    end

    if input.KeyCode == Enum.KeyCode.F10 then
        frame.Visible = not frame.Visible
        return
    end

    local nm = tostring(input.UserInputType.Name) .. "/" .. tostring(input.KeyCode.Name)
    if nm ~= "MouseMovement/MouseMovement" and nm ~= "Keyboard/Unknown" then
        lastInputLabel.Text = "último: " .. nm
    end

    local now = tick()
    if now - lastTrigger < 0.1 then return end

    if (isBtn4(input) or input.KeyCode == Enum.KeyCode.F1) and slots[1].enabled then
        if not heldSlot1 then
            heldSlot1 = true
            lastTrigger = now
            comboLoop(slots[1], function() return heldSlot1 end)
        end
        return
    end

    if (isBtn5(input) or input.KeyCode == Enum.KeyCode.F2) and slots[2].enabled then
        if not heldSlot2 then
            heldSlot2 = true
            lastTrigger = now
            comboLoop(slots[2], function() return heldSlot2 end)
        end
        return
    end
end)
addCleanup(function() inputConn:Disconnect() end)

local inputEndConn = UserInputService.InputEnded:Connect(function(input)
    if isBtn4(input) or input.KeyCode == Enum.KeyCode.F1 then heldSlot1 = false end
    if isBtn5(input) or input.KeyCode == Enum.KeyCode.F2 then heldSlot2 = false end
end)
addCleanup(function() inputEndConn:Disconnect() end)

-- ===== Super Jump no G =====
local jumping = false
local function superJump()
    if jumping then return end
    local char = LP.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    if hum.Health <= 0 then return end

    jumping = true
    local origJumpPower = hum.JumpPower
    local origUseJumpPower = hum.UseJumpPower
    local origJumpHeight = hum.JumpHeight

    pcall(function()
        hum.UseJumpPower = true
        hum.JumpPower = cfg.jumpPower
    end)

    task.wait(0.02)
    tapKey(Enum.KeyCode.Space, 0.05)

    task.wait(cfg.restoreDelay)
    if char and char.Parent and hum and hum.Parent then
        pcall(function()
            hum.JumpPower = origJumpPower
            hum.UseJumpPower = origUseJumpPower
            hum.JumpHeight = origJumpHeight
        end)
    end
    jumping = false
end

local gConn = UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.G and toggles.SuperJumpG then
        task.spawn(superJump)
    end
end)
addCleanup(function() gConn:Disconnect() end)

_G.RATPANEL = {
    toggles = toggles,
    cfg = cfg,
    slots = slots,
    show = function() frame.Visible = true end,
    hide = function() frame.Visible = false end,
    boost = startGuitarBoost,
    zBoost = startZBoost,
    forceZ = tryZBoost,
}

print("[RatPanel v20] carregado. Multi-detector de Soru ativo (HUD/Char/CFrame/CommF).")
