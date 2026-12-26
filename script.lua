local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local LocalPlayer = Players.LocalPlayer

local settings = {
    esp = true,
    autoDodge = true,
    autoAttack = true,
    speedHack = false,
    jumpHack = false,
    dodgeDistance = 45,
    safeDistance = 28,
    attackDistance = 8,
    speedValue = 28,
    jumpValue = 65,
    allyColor = Color3.fromRGB(0, 255, 0),
    enemyColor = Color3.fromRGB(255, 0, 0),
    neutralColor = Color3.fromRGB(0, 255, 0),
    fallbackAllEnemies = true,
}

local recommended = {
    esp = true,
    autoDodge = true,
    autoAttack = true,
    speedHack = false,
    jumpHack = false,
    dodgeDistance = 45,
    safeDistance = 28,
    attackDistance = 8,
    speedValue = 28,
    jumpValue = 65,
}

local binds = {
    esp = Enum.KeyCode.Q,
    autoDodge = Enum.KeyCode.E,
    autoAttack = Enum.KeyCode.R,
    speedHack = Enum.KeyCode.F,
    jumpHack = Enum.KeyCode.G,
}

local featureLabels = {
    esp = "Role ESP",
    autoDodge = "Auto Dodge",
    autoAttack = "Auto Attack",
    speedHack = "Speed Boost",
    jumpHack = "Jump Boost",
}

local highlights = {}
local gui = nil
local mainFrame = nil
local tabButtons = {}
local tabFrames = {}
local toggleWidgets = {}
local bindButtons = {}
local sliders = {}
local bindRows = {}
local listeningBind = nil
local lastDodge = 0
local lastAttack = 0
local manualMove = false
local loadingDone = false
local lastHealth = nil
local running = true
local collapsed = false
local lastGroundCheck = 0
local spawnProtectUntil = 0
local evadeCooldown = 0
local evadeBoostActive = false
local evadeVelocity = nil

local ACCENT = Color3.fromRGB(140, 70, 255)
local BG_DARK = Color3.fromRGB(10, 10, 12)
local BG_CARD = Color3.fromRGB(18, 18, 22)
local BG_CARD_ON = Color3.fromRGB(26, 22, 38)
local TEXT_MAIN = Color3.fromRGB(245, 245, 250)
local TEXT_DIM = Color3.fromRGB(130, 130, 145)
local STROKE_COLOR = Color3.fromRGB(38, 38, 46)

local function readValue(obj)
    if not obj then return nil end
    if obj:IsA("StringValue") then return obj.Value end
    if obj:IsA("ObjectValue") then return obj.Value and obj.Value.Name end
    if obj:IsA("BoolValue") then return obj.Value and "true" or "false" end
    return nil
end

local function classify(value)
    if value == nil then return nil end
    if typeof(value) == "boolean" then return value and "killer" or "innocent" end
    local s = tostring(value):lower()
    if s:find("kill") or s:find("murder") or s:find("slasher") or s:find("traitor") or s:find("hunter") then return "killer" end
    if s:find("innocent") or s:find("civil") or s:find("survivor") or s:find("good") or s:find("citizen") then return "innocent" end
    return nil
end

local function getRole(plr)
    local char = plr.Character
    for _, parent in ipairs({char, plr}) do
        if parent then
            for _, name in ipairs({"Role", "Team", "Killer", "Murderer", "IsKiller", "IsMurderer", "Side", "Faction"}) do
                local obj = parent:FindFirstChild(name)
                if obj then
                    local c = classify(readValue(obj))
                    if c then return c end
                    if obj:IsA("Folder") then
                        local c2 = classify(obj.Name)
                        if c2 then return c2 end
                    end
                end
            end
        end
    end
    for _, parent in ipairs({char, plr}) do
        if parent then
            for _, attr in ipairs({"Role", "Team", "IsKiller", "IsMurderer", "Side", "Faction"}) do
                local c = classify(parent:GetAttribute(attr))
                if c then return c end
            end
        end
    end
    if plr.Team then
        local c = classify(plr.Team.Name)
        if c then return c end
    end
    if char then
        local tool = char:FindFirstChildOfClass("Tool")
        if tool then
            local n = tool.Name:lower()
            if n:find("knife") or n:find("sword") or n:find("weapon") or n:find("blade") or n:find("gun") or n:find("axe") then return "killer" end
        end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum and hum.MaxHealth > 150 then return "killer" end
    end
    return "unknown"
end

local function isAlly(plr)
    if plr == LocalPlayer then return true end
    local role = getRole(plr)
    if role == "killer" then return false end
    if role == "innocent" then return true end
    if settings.fallbackAllEnemies then return false end
    return true
end

local function getColorFor(plr)
    if plr == LocalPlayer then return settings.allyColor end
    local role = getRole(plr)
    if role == "killer" then return settings.enemyColor end
    if role == "innocent" then return settings.neutralColor end
    if settings.fallbackAllEnemies then return settings.enemyColor end
    return settings.neutralColor
end

local function addHighlight(char, plr)
    if not char or plr == LocalPlayer or highlights[char] then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local box = Instance.new("BoxHandleAdornment")
    box.Adornee = hrp
    box.Size = Vector3.new(2, 5, 2)
    box.AlwaysOnTop = false
    box.Transparency = 0.6
    box.Color3 = getColorFor(plr)
    box.ZIndex = 5
    box.Parent = hrp
    highlights[char] = box
end

local function removeHighlight(char)
    if highlights[char] then
        highlights[char]:Destroy()
        highlights[char] = nil
    end
end

local function refreshColors()
    for _, plr in pairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character then
            local box = highlights[plr.Character]
            if box then box.Color3 = getColorFor(plr) end
        end
    end
end

local function setupPlayer(plr)
    if plr == LocalPlayer then return end
    plr.CharacterAdded:Connect(function(char)
        task.wait(0.5)
        if settings.esp and running then addHighlight(char, plr) end
    end)
    if plr.Character and settings.esp and running then addHighlight(plr.Character, plr) end
end

for _, plr in pairs(Players:GetPlayers()) do setupPlayer(plr) end
Players.PlayerAdded:Connect(setupPlayer)

local function getNearestEnemy()
    local myChar = LocalPlayer.Character
    if not myChar or not myChar:FindFirstChild("HumanoidRootPart") then return nil, math.huge end
    local myPos = myChar.HumanoidRootPart.Position
    local nearest, dist = nil, math.huge
    for _, plr in pairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and not isAlly(plr) and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") then
            local d = (plr.Character.HumanoidRootPart.Position - myPos).Magnitude
            if d < dist then nearest, dist = plr.Character, d end
        end
    end
    return nearest, dist
end

local function getEnemiesInRange(range)
    local myChar = LocalPlayer.Character
    if not myChar or not myChar:FindFirstChild("HumanoidRootPart") then return {} end
    local myPos = myChar.HumanoidRootPart.Position
    local list = {}
    for _, plr in pairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and not isAlly(plr) and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") then
            local d = (plr.Character.HumanoidRootPart.Position - myPos).Magnitude
            if d < range then table.insert(list, {char = plr.Character, dist = d}) end
        end
    end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    return list
end

local function applySpeedJump()
    local char = LocalPlayer.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    if settings.speedHack then hum.WalkSpeed = math.clamp(settings.speedValue, 16, 35) else hum.WalkSpeed = 16 end
    if settings.jumpHack then hum.JumpPower = math.clamp(settings.jumpValue, 50, 80) else hum.JumpPower = 50 end
end

local function getEnemyVelocity(enemy)
    local hrp = enemy:FindFirstChild("HumanoidRootPart")
    if not hrp then return Vector3.new(0, 0, 0) end
    return hrp.AssemblyLinearVelocity
end

local function isEnemyAttacking(enemy)
    local hum = enemy:FindFirstChildOfClass("Humanoid")
    if not hum then return false end
    local state = hum:GetState()
    if state == Enum.HumanoidStateType.Attack or state == Enum.HumanoidStateType.Landed then return true end
    local tool = enemy:FindFirstChildOfClass("Tool")
    if tool and tool.Enabled == false then return true end
    return false
end

local function applyEvadeVelocity(dir, speed, duration)
    local myChar = LocalPlayer.Character
    if not myChar then return end
    local hrp = myChar:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local bv = hrp:FindFirstChild("VoidEvade")
    if not bv then
        bv = Instance.new("BodyVelocity")
        bv.Name = "VoidEvade"
        bv.MaxForce = Vector3.new(1e5, 0, 1e5)
        bv.P = 1e5
        bv.Parent = hrp
        evadeVelocity = bv
    end
    bv.Velocity = Vector3.new(dir.X, 0, dir.Z).Unit * speed
    task.delay(duration, function()
        if bv and bv.Parent then
            bv:Destroy()
            if evadeVelocity == bv then evadeVelocity = nil end
        end
    end)
end

local function boostSpeed(duration)
    if evadeBoostActive then return end
    evadeBoostActive = true
    local char = LocalPlayer.Character
    if char then
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then
            local old = hum.WalkSpeed
            hum.WalkSpeed = 35
            task.delay(duration, function()
                if hum and hum.Parent then hum.WalkSpeed = old end
                evadeBoostActive = false
            end)
        end
    end
end

local function safeDodge(force)
    local myChar = LocalPlayer.Character
    if not myChar or not myChar:FindFirstChild("HumanoidRootPart") then return end
    local myHRP = myChar.HumanoidRootPart
    local now = tick()
    if now < evadeCooldown and not force then return end

    local enemies = getEnemiesInRange(settings.safeDistance + 18)
    if #enemies == 0 then return end
    local enemy = enemies[1].char
    if not enemy or not enemy:FindFirstChild("HumanoidRootPart") then return end
    local enemyHRP = enemy.HumanoidRootPart

    local enemyVel = getEnemyVelocity(enemy)
    local predictPos = enemyHRP.Position + enemyVel * 0.5
    local away = myHRP.Position - predictPos
    if away.Magnitude < 0.1 then away = Vector3.new(1, 0, 0) end
    away = away.Unit

    local side = Vector3.new(-away.Z, 0, away.X)
    if math.random() > 0.5 then side = -side end

    local dir = (away * 0.7 + side * 0.7).Unit
    local speed = force and 85 or 65
    local duration = force and 0.2 or 0.28

    applyEvadeVelocity(dir, speed, duration)
    boostSpeed(0.5)

    evadeCooldown = now + (force and 0.25 or 0.45)
    lastDodge = now

    if force and myHRP.Position.Y < 20 then
        myHRP.CFrame = CFrame.new(myHRP.Position.X, 50, myHRP.Position.Z)
    end
end

local function tryAttack(enemy)
    local myChar = LocalPlayer.Character
    if not myChar or not enemy then return end
    local tool = myChar:FindFirstChildOfClass("Tool")
    if tool and tool:FindFirstChild("Handle") and tool.Enabled ~= false then
        pcall(function() tool:Activate() end)
    end
end

local function cleanup()
    running = false
    for _, box in pairs(highlights) do pcall(function() box:Destroy() end) end
    highlights = {}
    if gui then pcall(function() gui:Destroy() end); gui = nil end
    local loading = LocalPlayer:FindFirstChild("PlayerGui"):FindFirstChild("VoidLoading")
    if loading then loading:Destroy() end
    print("[Void Forsaken] Script unloaded")
end

local function refreshWidgets()
    for key, w in pairs(toggleWidgets) do
        local on = settings[key]
        w.card.BackgroundColor3 = on and BG_CARD_ON or BG_CARD
        w.circle.BackgroundColor3 = on and ACCENT or Color3.fromRGB(14, 14, 18)
        w.circleStroke.Color = on and Color3.fromRGB(200, 160, 255) or Color3.fromRGB(70, 70, 82)
        w.status.Text = on and "ON" or "OFF"
        w.status.TextColor3 = on and ACCENT or Color3.fromRGB(110, 110, 125)
        w.label.TextColor3 = on and TEXT_MAIN or Color3.fromRGB(170, 170, 185)
    end
    for _, s in pairs(sliders) do
        if s.update then s.update() end
    end
    for key, row in pairs(bindRows) do
        local keyName = binds[key] and binds[key].Name or "NONE"
        row.value.Text = '"' .. keyName .. '"'
    end
    for key, btn in pairs(bindButtons) do
        if listeningBind == key then
            btn.Text = "Press key..."
        else
            local keyName = binds[key] and binds[key].Name or "-"
            btn.Text = "Bind: " .. keyName
        end
    end
end

local function buildLoading()
    local screen = Instance.new("ScreenGui")
    screen.Name = "VoidLoading"
    screen.ResetOnSpawn = false
    screen.IgnoreGuiInset = true
    screen.Parent = LocalPlayer:WaitForChild("PlayerGui")

    local bg = Instance.new("Frame")
    bg.Size = UDim2.new(0.6, 0, 0.5, 0)
    bg.Position = UDim2.new(0.2, 0, 0.25, 0)
    bg.BackgroundColor3 = Color3.fromRGB(8, 8, 10)
    bg.BorderSizePixel = 0
    bg.Parent = screen

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 14)
    corner.Parent = bg

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(70, 35, 120)
    stroke.Thickness = 1.5
    stroke.Parent = bg

    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(25, 10, 45)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(5, 5, 8)),
    })
    gradient.Rotation = 45
    gradient.Parent = bg

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, 0, 0, 60)
    title.Position = UDim2.new(0, 0, 0.25, 0)
    title.BackgroundTransparency = 1
    title.Text = "VOID FORSAKEN"
    title.TextColor3 = TEXT_MAIN
    title.Font = Enum.Font.GothamBlack
    title.TextSize = 38
    title.Parent = bg

    local subtitle = Instance.new("TextLabel")
    subtitle.Size = UDim2.new(1, 0, 0, 24)
    subtitle.Position = UDim2.new(0, 0, 0.25, 65)
    subtitle.BackgroundTransparency = 1
    subtitle.Text = "by Void"
    subtitle.TextColor3 = ACCENT
    subtitle.Font = Enum.Font.Gotham
    subtitle.TextSize = 16
    subtitle.Parent = bg

    local barBg = Instance.new("Frame")
    barBg.Size = UDim2.new(0.7, 0, 0, 6)
    barBg.Position = UDim2.new(0.15, 0, 0.72, 0)
    barBg.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
    barBg.BorderSizePixel = 0
    barBg.Parent = bg

    local barFill = Instance.new("Frame")
    barFill.Size = UDim2.new(0, 0, 1, 0)
    barFill.BackgroundColor3 = ACCENT
    barFill.BorderSizePixel = 0
    barFill.Parent = barBg

    local status = Instance.new("TextLabel")
    status.Size = UDim2.new(1, 0, 0, 20)
    status.Position = UDim2.new(0, 0, 0.72, 14)
    status.BackgroundTransparency = 1
    status.Text = "Loading..."
    status.TextColor3 = Color3.fromRGB(180, 180, 195)
    status.Font = Enum.Font.Gotham
    status.TextSize = 13
    status.Parent = bg

    local steps = {"Loading modules...", "Initializing ESP...", "Connecting...", "Loading AutoDodge...", "Loading AutoAttack...", "Ready!"}
    task.spawn(function()
        for i = 1, #steps do
            if not running then screen:Destroy() return end
            status.Text = steps[i]
            TweenService:Create(barFill, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {Size = UDim2.new(i / #steps, 0, 1, 0)}):Play()
            task.wait(0.35)
        end
        task.wait(0.4)
        if not running then screen:Destroy() return end
        for _, o in ipairs({bg, title, subtitle, barBg, barFill, status}) do
            TweenService:Create(o, TweenInfo.new(0.5), o:IsA("TextLabel") and {TextTransparency = 1} or {BackgroundTransparency = 1}):Play()
        end
        task.wait(0.6)
        screen:Destroy()
        loadingDone = true
    end)
end

local function makeDraggable(frame, dragArea)
    local dragging, dragInput, dragStart, startPos = false, nil, nil, nil
    dragArea.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = frame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    dragArea.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then dragInput = input end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if input == dragInput and dragging then
            local delta = input.Position - dragStart
            frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
end

local function switchTab(name)
    for key, frame in pairs(tabFrames) do
        frame.Visible = (key == name)
    end
    for key, btn in pairs(tabButtons) do
        local active = (key == name)
        btn.BackgroundColor3 = active and Color3.fromRGB(28, 24, 42) or Color3.fromRGB(16, 16, 20)
        btn.TextColor3 = active and TEXT_MAIN or TEXT_DIM
        local line = btn:FindFirstChild("Line")
        if line then line.BackgroundColor3 = active and ACCENT or Color3.fromRGB(40, 40, 48) end
    end
end

local function makeSlider(parent, label, key, min, max, y, suffix)
    local holder = Instance.new("Frame")
    holder.Size = UDim2.new(1, 0, 0, 60)
    holder.Position = UDim2.new(0, 0, 0, y)
    holder.BackgroundColor3 = BG_CARD
    holder.BorderSizePixel = 0
    holder.Parent = parent
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 8); c.Parent = holder
    local st = Instance.new("UIStroke"); st.Color = STROKE_COLOR; st.Thickness = 1; st.Parent = holder

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -90, 0, 22)
    lbl.Position = UDim2.new(0, 12, 0, 6)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.TextColor3 = Color3.fromRGB(210, 210, 225)
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 14
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = holder

    local valLbl = Instance.new("TextLabel")
    valLbl.Size = UDim2.new(0, 70, 0, 22)
    valLbl.Position = UDim2.new(1, -80, 0, 6)
    valLbl.BackgroundTransparency = 1
    valLbl.Text = tostring(settings[key]) .. (suffix or "")
    valLbl.TextColor3 = ACCENT
    valLbl.Font = Enum.Font.GothamBold
    valLbl.TextSize = 14
    valLbl.TextXAlignment = Enum.TextXAlignment.Right
    valLbl.Parent = holder

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, -24, 0, 8)
    track.Position = UDim2.new(0, 12, 0, 38)
    track.BackgroundColor3 = Color3.fromRGB(35, 35, 42)
    track.BorderSizePixel = 0
    track.Parent = holder
    local tc = Instance.new("UICorner"); tc.CornerRadius = UDim.new(1, 0); tc.Parent = track

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new((settings[key] - min) / (max - min), 0, 1, 0)
    fill.BackgroundColor3 = ACCENT
    fill.BorderSizePixel = 0
    fill.Parent = track
    local fc = Instance.new("UICorner"); fc.CornerRadius = UDim.new(1, 0); fc.Parent = fill

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 16, 0, 16)
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Position = UDim2.new((settings[key] - min) / (max - min), 0, 0.5, 0)
    knob.BackgroundColor3 = Color3.fromRGB(245, 245, 250)
    knob.BorderSizePixel = 0
    knob.ZIndex = 3
    knob.Parent = track
    local kc = Instance.new("UICorner"); kc.CornerRadius = UDim.new(1, 0); kc.Parent = knob
    local ks = Instance.new("UIStroke"); ks.Color = ACCENT; ks.Thickness = 2; ks.Parent = knob

    local dragging = false
    local function updateFromX(x)
        local rel = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        local val = math.floor(min + (max - min) * rel + 0.5)
        settings[key] = val
        local alpha = (val - min) / (max - min)
        fill.Size = UDim2.new(alpha, 0, 1, 0)
        knob.Position = UDim2.new(alpha, 0, 0.5, 0)
        valLbl.Text = tostring(val) .. (suffix or "")
        if key == "speedValue" or key == "jumpValue" then applySpeedJump() end
    end

    track.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            updateFromX(input.Position.X)
        end
    end)
    knob.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            updateFromX(input.Position.X)
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            updateFromX(input.Position.X)
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    sliders[key] = {
        update = function()
            local alpha = (settings[key] - min) / (max - min)
            fill.Size = UDim2.new(alpha, 0, 1, 0)
            knob.Position = UDim2.new(alpha, 0, 0.5, 0)
            valLbl.Text = tostring(settings[key]) .. (suffix or "")
        end
    }
end

local function buildGUI()
    local screen = Instance.new("ScreenGui")
    screen.Name = "VoidForsakenUI"
    screen.ResetOnSpawn = false
    screen.Parent = LocalPlayer:WaitForChild("PlayerGui")
    gui = screen

    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(0, 760, 0, 560)
    frame.Position = UDim2.new(0.5, -380, 0.5, -280)
    frame.BackgroundColor3 = BG_DARK
    frame.BorderSizePixel = 0
    frame.Parent = screen
    mainFrame = frame
    local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0, 10); corner.Parent = frame
    local stroke = Instance.new("UIStroke"); stroke.Color = Color3.fromRGB(32, 32, 38); stroke.Thickness = 1; stroke.Parent = frame

    local header = Instance.new("Frame")
    header.Size = UDim2.new(1, 0, 0, 76)
    header.BackgroundTransparency = 1
    header.Parent = frame
    makeDraggable(frame, header)

    local logo = Instance.new("TextLabel")
    logo.Size = UDim2.new(0, 42, 0, 42)
    logo.Position = UDim2.new(0, 24, 0, 16)
    logo.BackgroundColor3 = ACCENT
    logo.Text = "V"
    logo.TextColor3 = Color3.fromRGB(255, 255, 255)
    logo.Font = Enum.Font.GothamBlack
    logo.TextSize = 22
    logo.BorderSizePixel = 0
    logo.Parent = header
    local logoCorner = Instance.new("UICorner"); logoCorner.CornerRadius = UDim.new(0, 10); logoCorner.Parent = logo

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(0, 300, 0, 28)
    title.Position = UDim2.new(0, 74, 0, 16)
    title.BackgroundTransparency = 1
    title.Text = "Void Forsaken"
    title.TextColor3 = TEXT_MAIN
    title.Font = Enum.Font.GothamBold
    title.TextSize = 20
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = header

    local by = Instance.new("TextLabel")
    by.Size = UDim2.new(0, 300, 0, 18)
    by.Position = UDim2.new(0, 74, 0, 42)
    by.BackgroundTransparency = 1
    by.Text = "by Void"
    by.TextColor3 = TEXT_DIM
    by.Font = Enum.Font.Gotham
    by.TextSize = 14
    by.TextXAlignment = Enum.TextXAlignment.Left
    by.Parent = header

    local minimizeBtn = Instance.new("TextButton")
    minimizeBtn.Size = UDim2.new(0, 32, 0, 32)
    minimizeBtn.Position = UDim2.new(1, -76, 0, 20)
    minimizeBtn.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
    minimizeBtn.BorderSizePixel = 0
    minimizeBtn.Text = "—"
    minimizeBtn.TextColor3 = Color3.fromRGB(200, 200, 210)
    minimizeBtn.Font = Enum.Font.GothamBold
    minimizeBtn.TextSize = 16
    minimizeBtn.Parent = header

    local closeBtn = Instance.new("TextButton")
    closeBtn.Size = UDim2.new(0, 32, 0, 32)
    closeBtn.Position = UDim2.new(1, -40, 0, 20)
    closeBtn.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
    closeBtn.BorderSizePixel = 0
    closeBtn.Text = "X"
    closeBtn.TextColor3 = Color3.fromRGB(200, 200, 210)
    closeBtn.Font = Enum.Font.GothamBold
    closeBtn.TextSize = 14
    closeBtn.Parent = header

    local tabsBar = Instance.new("Frame")
    tabsBar.Size = UDim2.new(0, 150, 1, -92)
    tabsBar.Position = UDim2.new(0, 16, 0, 76)
    tabsBar.BackgroundTransparency = 1
    tabsBar.Parent = frame

    local content = Instance.new("Frame")
    content.Size = UDim2.new(1, -190, 1, -92)
    content.Position = UDim2.new(0, 174, 0, 76)
    content.BackgroundTransparency = 1
    content.Parent = frame

    local function makeTabButton(name, label, y)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, 0, 0, 48)
        btn.Position = UDim2.new(0, 0, 0, y)
        btn.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
        btn.BorderSizePixel = 0
        btn.Text = "   " .. label
        btn.TextColor3 = TEXT_DIM
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 14
        btn.TextXAlignment = Enum.TextXAlignment.Left
        btn.Parent = tabsBar
        local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 8); c.Parent = btn
        local line = Instance.new("Frame")
        line.Name = "Line"
        line.Size = UDim2.new(0, 3, 0.6, 0)
        line.Position = UDim2.new(0, 0, 0.2, 0)
        line.BackgroundColor3 = Color3.fromRGB(40, 40, 48)
        line.BorderSizePixel = 0
        line.Parent = btn
        tabButtons[name] = btn
        btn.MouseButton1Click:Connect(function() switchTab(name) end)
    end

    makeTabButton("func", "Features", 0)
    makeTabButton("settings", "Settings", 56)
    makeTabButton("binds", "Binds", 112)
    makeTabButton("info", "Info", 168)

    local funcTab = Instance.new("Frame")
    funcTab.Size = UDim2.new(1, 0, 1, 0)
    funcTab.BackgroundTransparency = 1
    funcTab.Parent =
