--V12

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")
local Remotes = ReplicatedStorage:WaitForChild("ClimbRemotes")
local Action = Remotes:WaitForChild("Action")
local TapRemote = Remotes:WaitForChild("Tap")

local TAP_DELAY = 0.05
local SCAN_DELAY = 0.35
local HATCH_CHECK_DELAY = 0.5
local HATCH_RESTART_COOLDOWN = 8
local HATCH_STOP_CONFIRMATIONS = 6
local HATCH_START_TIMEOUT = 12
local GOLD_TIMEOUT = 10
local CLAIM_CHECK_DELAY = 0.15

local EGG_POSITION = Vector3.new(34, 4, 130)
local GOLD_POSITION = Vector3.new(14, 3, 152)
local FALLBACK_POSITION = Vector3.new(7, 3, 136)

local automation = false
local autoTap = false
local unloaded = false
local busy = false
local currentQuestKey = nil
local goldenRecoveryKey = nil
local selectedGoldenPet = "cupcake_pup"

local hatchLocked = false
local lastHatchActivation = 0
local hatchState = "idle"

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "QuestAutomationGUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 999999999
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Global
ScreenGui.Parent = PlayerGui

local Main = Instance.new("Frame")
Main.Size = UDim2.new(0, 230, 0, 210)
Main.AnchorPoint = Vector2.new(0.5, 0.5)
Main.Position = UDim2.fromScale(0.5, 0.5)
Main.BackgroundColor3 = Color3.fromRGB(25, 27, 34)
Main.BorderSizePixel = 0
Main.Active = true
Main.Draggable = true
Main.ZIndex = 100
Main.Parent = ScreenGui
Instance.new("UICorner", Main).CornerRadius = UDim.new(0, 10)

local Stroke = Instance.new("UIStroke")
Stroke.Color = Color3.fromRGB(75, 85, 105)
Stroke.Thickness = 1
Stroke.Parent = Main

local function makeLabel(parent, text, size, position, color)
    local label = Instance.new("TextLabel")
    label.Size = size
    label.Position = position
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = color or Color3.fromRGB(235, 235, 240)
    label.Font = Enum.Font.Gotham
    label.TextSize = 12
    label.ZIndex = parent.ZIndex + 1
    label.Parent = parent
    return label
end

local Header = makeLabel(Main, "QUEST AUTOMATION", UDim2.new(1, -55, 0, 30), UDim2.new(0, 10, 0, 3), Color3.fromRGB(130, 190, 255))
Header.Font = Enum.Font.GothamBold

local Close = Instance.new("TextButton")
Close.Size = UDim2.new(0, 28, 0, 25)
Close.Position = UDim2.new(1, -33, 0, 5)
Close.Text = "X"
Close.TextColor3 = Color3.fromRGB(255, 120, 120)
Close.BackgroundColor3 = Color3.fromRGB(48, 43, 48)
Close.Font = Enum.Font.GothamBold
Close.TextSize = 13
Close.ZIndex = 102
Close.Parent = Main
Instance.new("UICorner", Close).CornerRadius = UDim.new(0, 6)

local function makeButton(text, y)
    local button = Instance.new("TextButton")
    button.Size = UDim2.new(1, -20, 0, 32)
    button.Position = UDim2.new(0, 10, 0, y)
    button.BackgroundColor3 = Color3.fromRGB(48, 54, 67)
    button.TextColor3 = Color3.fromRGB(245, 245, 245)
    button.Text = text
    button.Font = Enum.Font.GothamBold
    button.TextSize = 12
    button.ZIndex = 102
    button.Parent = Main
    Instance.new("UICorner", button).CornerRadius = UDim.new(0, 7)
    return button
end

local QuestButton = makeButton("QUEST AUTOMATION: OFF", 40)
local TapButton = makeButton("AUTO TAP: OFF", 78)
local PetButton = makeButton("GOLDEN PET: cupcake_pup", 116)
local MinButton = makeButton("MINIMIZE", 154)

local PetPage = Instance.new("Frame")
PetPage.Size = UDim2.new(0, 220, 0, 142)
PetPage.AnchorPoint = Vector2.new(0.5, 0.5)
PetPage.Position = UDim2.fromScale(0.5, 0.5)
PetPage.BackgroundColor3 = Color3.fromRGB(25, 27, 34)
PetPage.BorderSizePixel = 0
PetPage.Visible = false
PetPage.ZIndex = 200
PetPage.Active = true
PetPage.Draggable = true
PetPage.Parent = ScreenGui
Instance.new("UICorner", PetPage).CornerRadius = UDim.new(0, 10)

local PetPageStroke = Instance.new("UIStroke")
PetPageStroke.Color = Color3.fromRGB(75, 85, 105)
PetPageStroke.Parent = PetPage

local PetTitle = makeLabel(PetPage, "SELECT GOLDEN MACHINE PET", UDim2.new(1, -16, 0, 26), UDim2.new(0, 8, 0, 5), Color3.fromRGB(130, 190, 255))
PetTitle.Font = Enum.Font.GothamBold

local function makePetOption(text, petId, y)
    local option = Instance.new("TextButton")
    option.Size = UDim2.new(1, -20, 0, 36)
    option.Position = UDim2.new(0, 10, 0, y)
    option.BackgroundColor3 = Color3.fromRGB(48, 54, 67)
    option.TextColor3 = Color3.fromRGB(245, 245, 245)
    option.Text = text
    option.Font = Enum.Font.GothamBold
    option.TextSize = 12
    option.ZIndex = 202
    option.Parent = PetPage
    Instance.new("UICorner", option).CornerRadius = UDim.new(0, 7)

    option.MouseButton1Click:Connect(function()
        selectedGoldenPet = petId
        PetButton.Text = "GOLDEN PET: " .. selectedGoldenPet
        PetPage.Visible = false
    end)

    return option
end

makePetOption("CUPCAKE PUP", "cupcake_pup", 38)
makePetOption("MARSHMALLOW SHEEP", "marshmallow_sheep", 82)

local Status = makeLabel(Main, "Status: Idle", UDim2.new(1, -20, 0, 20), UDim2.new(0, 10, 0, 184), Color3.fromRGB(170, 180, 195))
Status.TextXAlignment = Enum.TextXAlignment.Left
Status.TextSize = 10

local Restore = Instance.new("TextButton")
Restore.Size = UDim2.new(0, 42, 0, 42)
Restore.AnchorPoint = Vector2.new(0.5, 0.5)
Restore.Position = UDim2.fromScale(0.5, 0.5)
Restore.Text = "Q"
Restore.TextColor3 = Color3.fromRGB(255, 255, 255)
Restore.BackgroundColor3 = Color3.fromRGB(35, 90, 145)
Restore.Font = Enum.Font.GothamBold
Restore.TextSize = 18
Restore.ZIndex = 300
Restore.Visible = false
Restore.Active = true
Restore.Draggable = true
Restore.Parent = ScreenGui
Instance.new("UICorner", Restore).CornerRadius = UDim.new(1, 0)

local function setStatus(text)
    if Status and Status.Parent then
        Status.Text = "Status: " .. text
    end
end

QuestButton.MouseButton1Click:Connect(function()
    automation = not automation
    QuestButton.Text = "QUEST AUTOMATION:" .. (automation and "ON" or "OFF")
    QuestButton.BackgroundColor3 = automation and Color3.fromRGB(35, 115, 75) or Color3.fromRGB(48, 54, 67)
    setStatus(automation and "Searching quests" or "Paused")
end)

TapButton.MouseButton1Click:Connect(function()
    autoTap = not autoTap
    TapButton.Text = "AUTO TAP:" .. (autoTap and "ON" or "OFF")
    TapButton.BackgroundColor3 = autoTap and Color3.fromRGB(35, 115, 75) or Color3.fromRGB(48, 54, 67)
end)

PetButton.MouseButton1Click:Connect(function()
    PetPage.Visible = true
end)

MinButton.MouseButton1Click:Connect(function()
    Main.Visible = false
    Restore.Visible = true
end)

Restore.MouseButton1Click:Connect(function()
    Main.Visible = true
    Restore.Visible = false
end)

Close.MouseButton1Click:Connect(function()
    unloaded = true
    automation = false
    autoTap = false
    hatchLocked = false
    ScreenGui:Destroy()
end)

task.spawn(function()
    while not unloaded do
        if ScreenGui.Parent then
            ScreenGui.DisplayOrder = 999999999
            ScreenGui.Enabled = true
        end
        task.wait(0.5)
    end
end)

local function walkTo(position)
    local character = Player.Character or Player.CharacterAdded:Wait()
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local root = character:FindFirstChild("HumanoidRootPart")

    if not humanoid or not root or humanoid.Health <= 0 or unloaded or not automation then
        return false
    end

    setStatus("Walking to destination")
    humanoid:MoveTo(position)

    local startedAt = tick()
    local lastMoveOrder = startedAt

    while automation and not unloaded and humanoid.Health > 0 do
        if not root.Parent then return false end
        if (root.Position - position).Magnitude <= 5 then return true end

        if tick() - lastMoveOrder >= 2 then
            humanoid:MoveTo(position)
            lastMoveOrder = tick()
        end

        if tick() - startedAt >= 45 then
            setStatus("Could not reach destination")
            return false
        end

        task.wait(0.2)
    end

    return false
end

local function getQuestPlate()
    local gui = PlayerGui:FindFirstChild("ClimbRebirth")
    if not gui then return nil end

    local panel = gui:FindFirstChild("RebirthPanel", true)
    if not panel then return nil end

    local inner = panel:FindFirstChild("Inner", true)
    if not inner then return nil end

    local body = inner:FindFirstChild("QuestBody", true)
    if not body then return nil end

    return body:FindFirstChild("Plate", true)
end

local function getSlotInfo(slot)
    local card = slot:FindFirstChild("Card")
    if not card then return nil end

    local title = card:FindFirstChild("Title", true)
    local bar = card:FindFirstChild("Bar", true)
    local label = bar and bar:FindFirstChild("Label", true)

    if not title or not label then return nil end

    return tostring(title.Text or ""), tostring(label.Text or "")
end

local function parseNumber(value)
    value = tostring(value):upper():gsub(",", "")
    local number = tonumber(value:match("[%d%.]+"))
    if not number then return nil end

    if value:find("K") then
        number *= 1000
    elseif value:find("M") then
        number *= 1000000
    end

    return number
end

local function getProgress(text)
    local first, second = text:match("([%d%.]+[KkMm]?)%s*/%s*([%d%.]+[KkMm]?)")
    if not first or not second then return nil, nil end
    return parseNumber(first), parseNumber(second)
end

local function makeQuestFromSlot(slot, id)
    if not slot or not slot.Visible then return nil end

    local title, progress = getSlotInfo(slot)
    if not title or title == "" then return nil end

    local lower = title:lower()
    local kind

    if lower:find("rebirth") then
        kind = "rebirth"
    elseif lower:find("golden") or lower:find("machine") then
        kind = "golden"
    elseif lower:find("egg") or lower:find("hatch") then
        kind = "egg"
    end

    if not kind then return nil end

    local current, required = getProgress(progress)

    return {
        id = id,
        title = title,
        progress = progress,
        current = current,
        required = required,
        kind = kind
    }
end

local function findQuestById(id)
    local plate = getQuestPlate()
    if not plate then return nil end
    return makeQuestFromSlot(plate:FindFirstChild("Quest" .. id), id)
end

local function findQuest()
    local plate = getQuestPlate()
    if not plate then return nil end

    for id = 1, 3 do
        local quest = makeQuestFromSlot(plate:FindFirstChild("Quest" .. id), id)
        if quest then return quest end
    end

    return nil
end

local function questComplete(quest)
    return quest and quest.current ~= nil and quest.required ~= nil and quest.current >= quest.required
end

local function getQuestClaimButton(quest)
    local plate = getQuestPlate()
    local slot = plate and plate:FindFirstChild("Quest" .. quest.id)
    local card = slot and slot:FindFirstChild("Card")
    local claim = card and card:FindFirstChild("Claim", true)

    if claim and claim:IsA("GuiButton") then
        return claim
    end

    return nil
end

local function isQuestClaimable(quest)
    if not quest then return false end
    local claim = getQuestClaimButton(quest)
    if claim then
        return claim.Visible and claim.Active
    end
    return questComplete(quest)
end

local function pressQuestClaim(quest)
    local claim = getQuestClaimButton(quest)
    if not claim or not claim.Visible or not claim.Active then return false end

    local pressed = false

    pcall(function()
        for _, connection in ipairs(getconnections(claim.Activated)) do
            if connection.Function then
                connection.Function()
                pressed = true
            end
        end
    end)

    if not pressed then
        pcall(function()
            for _, connection in ipairs(getconnections(claim.MouseButton1Click)) do
                if connection.Function then
                    connection.Function()
                    pressed = true
                end
            end
        end)
    end

    return pressed
end

local function getQuestKey(quest)
    return quest.kind .. "_" .. quest.id .. "_" .. quest.title
end

local function sameQuest(quest)
    local latest = findQuestById(quest.id)
    return latest and latest.kind == quest.kind and latest.title == quest.title
end

local function claimQuestUntilConfirmed(quest)
    local key = getQuestKey(quest)
    local attempt = 0

    while automation and not unloaded do
        local latest = findQuestById(quest.id)

        if not latest or getQuestKey(latest) ~= key then
            setStatus(quest.kind .. " claim confirmed")
            return true
        end

        local claim = getQuestClaimButton(latest)

        if claim and claim.Visible and claim.Active then
            attempt += 1
            setStatus("Claiming " .. latest.kind .. " #" .. latest.id .. " - " .. attempt)
            pressQuestClaim(latest)

            pcall(function()
                Action:InvokeServer("quest", latest.id)
            end)
        elseif questComplete(latest) then
            attempt += 1
            setStatus("Retrying " .. latest.kind .. " claim - " .. attempt)

            pcall(function()
                Action:InvokeServer("quest", latest.id)
            end)
        else
            setStatus("Waiting for " .. latest.kind .. " claim")
            return false
        end

        task.wait(CLAIM_CHECK_DELAY)
    end

    return false
end

local function getStopButton()
    local eggCard = PlayerGui:FindFirstChild("EggCard")
    if not eggCard then return nil end

    for _, object in ipairs(eggCard:GetDescendants()) do
        if object:IsA("GuiButton") and object.Visible then
            local name = object.Name:lower()
            local text = ""

            pcall(function()
                text = tostring(object.Text):lower()
            end)

            if name == "stop" or name:find("stop") or text == "stop" then
                return object
            end
        end
    end

    return nil
end

local function isAutoHatching()
    return getStopButton() ~= nil
end

local function getPurpleAutoButton()
    local eggCard = PlayerGui:FindFirstChild("EggCard")
    if not eggCard then return nil end

    local scaler = eggCard:FindFirstChild("Scaler")
    local root = scaler and scaler:FindFirstChild("Root")
    local keys = root and root:FindFirstChild("Keys")
    local auto = keys and keys:FindFirstChild("Auto")
    local button = auto and auto:FindFirstChild("Button")
    local body = button and button:FindFirstChild("Body")

    return body and body:FindFirstChild("Face")
end

local function activateButton(button)
    if not button then return false end

    local success = pcall(function()
        local connections = getconnections(button.Activated)

        for _, connection in ipairs(connections) do
            if connection.Function then
                connection.Function()
                break
            end
        end
    end)

    return success
end

local function waitForHatchState(expected, timeout)
    local deadline = tick() + timeout
    local confirmations = 0

    while automation and not unloaded and tick() < deadline do
        if isAutoHatching() == expected then
            confirmations += 1
            if confirmations >= 3 then
                return true
            end
        else
            confirmations = 0
        end

        task.wait(HATCH_CHECK_DELAY)
    end

    return false
end

local function startAutoHatch()
    if hatchLocked then
        return true
    end

    if isAutoHatching() then
        hatchLocked = true
        hatchState = "running"
        return true
    end

    local remaining = HATCH_RESTART_COOLDOWN - (tick() - lastHatchActivation)
    if remaining > 0 then
        setStatus("Waiting for hatch cooldown")
        task.wait(remaining)
    end

    if not automation or unloaded then return false end

    if isAutoHatching() then
        hatchLocked = true
        hatchState = "running"
        return true
    end

    local button = getPurpleAutoButton()
    if not button then
        setStatus("Auto button not found")
        return false
    end

    hatchLocked = true
    hatchState = "starting"
    lastHatchActivation = tick()

    setStatus("Starting Auto Hatch")
    activateButton(button)

    if waitForHatchState(true, HATCH_START_TIMEOUT) then
        hatchState = "running"
        setStatus("Auto Hatch running")
        return true
    end

    hatchState = "uncertain"
    setStatus("Waiting for Auto Hatch")
    return false
end

local function stopAutoHatch()
    hatchLocked = true
    hatchState = "finished"
end

local function runGoldenFallback(goldenKey)
    setStatus("Fallback: moving to waypoint")

    if not walkTo(FALLBACK_POSITION) then return false end
    if not automation or unloaded then return false end

    setStatus("Fallback: returning to Golden Machine")
    if not walkTo(GOLD_POSITION) then return false end
    if not automation or unloaded then return false end

    local latest = findQuestById(goldenKey.id)

    if not latest or latest.kind ~= "golden" or getQuestKey(latest) ~= goldenKey.key then
        goldenRecoveryKey = nil
        setStatus("Golden quest changed")
        return true
    end

    if isQuestClaimable(latest) or questComplete(latest) then
        setStatus("Golden quest complete - claiming")
        claimQuestUntilConfirmed(latest)
        goldenRecoveryKey = nil
        return true
    end

    setStatus("Fallback: retrying Golden Machine")

    pcall(function()
        Action:InvokeServer("machine", "golden", selectedGoldenPet, 1)
    end)

    local retryDeadline = tick() + GOLD_TIMEOUT

    while automation and not unloaded and tick() < retryDeadline do
        latest = findQuestById(goldenKey.id)

        if not latest or latest.kind ~= "golden" or getQuestKey(latest) ~= goldenKey.key then
            goldenRecoveryKey = nil
            setStatus("Golden quest completed")
            return true
        end

        if isQuestClaimable(latest) or questComplete(latest) then
            setStatus("Golden quest complete - claiming")
            claimQuestUntilConfirmed(latest)
            goldenRecoveryKey = nil
            return true
        end

        task.wait(0.1)
    end

    latest = findQuestById(goldenKey.id)

    if not latest or latest.kind ~= "golden" or getQuestKey(latest) ~= goldenKey.key then
        goldenRecoveryKey = nil
        return true
    end

    if isQuestClaimable(latest) or questComplete(latest) then
        claimQuestUntilConfirmed(latest)
        goldenRecoveryKey = nil
        return true
    end

    goldenRecoveryKey = {
        id = goldenKey.id,
        key = goldenKey.key
    }

    setStatus("Golden fallback failed - will retry later")
    return false
end

local function handleRebirth(quest)
    setStatus("Completing Rebirth")

    while automation and not unloaded and sameQuest(quest) do
        local latest = findQuestById(quest.id)

        if questComplete(latest) or isQuestClaimable(latest) then
            claimQuestUntilConfirmed(quest)
            return
        end

        local amount = latest and latest.required and latest.current
            and math.max(1, latest.required - latest.current)
            or 1

        pcall(function()
            Action:InvokeServer("rebirth", amount)
        end)

        task.wait(0.25)
    end
end

local function useGoldenMachine()
    pcall(function()
        Action:InvokeServer("machine", "golden", selectedGoldenPet, 1)
    end)
end

local function handleGolden(quest)
    local goldenKey = {
        id = quest.id,
        key = getQuestKey(quest)
    }

    local recoveryAlreadyDone = goldenRecoveryKey
        and goldenRecoveryKey.id == goldenKey.id
        and goldenRecoveryKey.key == goldenKey.key

    setStatus("Going to Golden Machine")

    if not walkTo(GOLD_POSITION) then return end
    if not automation or unloaded or not sameQuest(quest) then return end

    local latest = findQuestById(quest.id)

    if not latest or latest.kind ~= "golden" or getQuestKey(latest) ~= goldenKey.key then
        return
    end

    if isQuestClaimable(latest) or questComplete(latest) then
        setStatus("Golden quest complete - claiming")
        claimQuestUntilConfirmed(latest)
        goldenRecoveryKey = nil
        return
    end

    setStatus(recoveryAlreadyDone and "Retrying Golden Machine after fallback" or "Using Golden Machine")
    useGoldenMachine()

    local deadline = tick() + GOLD_TIMEOUT

    while automation and not unloaded and tick() < deadline do
        latest = findQuestById(quest.id)

        if not latest or latest.kind ~= "golden" or getQuestKey(latest) ~= goldenKey.key then
            goldenRecoveryKey = nil
            return
        end

        if isQuestClaimable(latest) or questComplete(latest) then
            setStatus("Golden quest complete - claiming")
            claimQuestUntilConfirmed(latest)
            goldenRecoveryKey = nil
            return
        end

        task.wait(0.1)
    end

    latest = findQuestById(quest.id)

    if not latest or latest.kind ~= "golden" or getQuestKey(latest) ~= goldenKey.key then
        goldenRecoveryKey = nil
        return
    end

    if isQuestClaimable(latest) or questComplete(latest) then
        claimQuestUntilConfirmed(latest)
        goldenRecoveryKey = nil
        return
    end

    if recoveryAlreadyDone then
        setStatus("Golden retry did not complete - will try later")
        return
    end

    setStatus("Golden not completed - starting fallback")
    runGoldenFallback(goldenKey)
end

local function handleEgg(quest)
    setStatus("Going to Egg")

    if not walkTo(EGG_POSITION) then return end
    if not automation or unloaded or not sameQuest(quest) then return end

    hatchLocked = false
    hatchState = "idle"
    lastHatchActivation = 0

    startAutoHatch()

    local stoppedChecks = 0
    local startedAt = tick()

    while automation and not unloaded do
        local latest = findQuestById(quest.id)

        if not latest or latest.kind ~= "egg" or latest.title ~= quest.title then
            hatchLocked = true
            hatchState = "finished"
            setStatus("Egg quest changed")
            break
        end

        if isQuestClaimable(latest) or questComplete(latest) then
            setStatus("Egg Quest Complete - claiming")
            hatchLocked = true
            hatchState = "finished"
            claimQuestUntilConfirmed(quest)
            break
        end

        if isAutoHatching() then
            stoppedChecks = 0
            hatchLocked = true
            hatchState = "running"
        else
            stoppedChecks += 1

            if hatchState == "starting" then
                if tick() - lastHatchActivation > HATCH_START_TIMEOUT then
                    hatchState = "idle"
                end
            elseif stoppedChecks >= HATCH_STOP_CONFIRMATIONS then
                if tick() - lastHatchActivation >= HATCH_RESTART_COOLDOWN then
                    hatchLocked = false
                    hatchState = "idle"
                    stoppedChecks = 0
                    setStatus("Auto Hatch stopped - restarting once")
                    startAutoHatch()
                end
            end
        end

        if tick() - startedAt > 3600 then
            startedAt = tick()
        end

        task.wait(HATCH_CHECK_DELAY)
    end
end

local function claimAllVisibleQuestButtons()
    local plate = getQuestPlate()
    if not plate then return end

    for id = 1, 3 do
        local quest = findQuestById(id)

        if quest then
            local claim = getQuestClaimButton(quest)

            if claim and claim.Visible and claim.Active then
                setStatus("Claiming " .. quest.kind .. " #" .. id)
                pressQuestClaim(quest)

                pcall(function()
                    Action:InvokeServer("quest", id)
                end)
            end
        end
    end
end

task.spawn(function()
    while not unloaded do
        if automation then
            pcall(claimAllVisibleQuestButtons)
        end
        task.wait(CLAIM_CHECK_DELAY)
    end
end)

task.spawn(function()
    while not unloaded do
        if autoTap then
            pcall(function()
                TapRemote:FireServer(4, 1)
            end)
        end
        task.wait(TAP_DELAY)
    end
end)

task.spawn(function()
    while not unloaded do
        if automation and not busy then
            local quest = findQuest()

            if quest then
                local key = getQuestKey(quest)

                if key ~= currentQuestKey then
                    currentQuestKey = key
                    busy = true

                    task.spawn(function()
                        local success, err = pcall(function()
                            if quest.kind == "rebirth" then
                                handleRebirth(quest)
                            elseif quest.kind == "golden" then
                                handleGolden(quest)
                            elseif quest.kind == "egg" then
                                handleEgg(quest)
                            end
                        end)

                        if not success then
                            warn("Quest handler error:", err)
                            setStatus("Handler error")
                        end

                        hatchLocked = false
                        hatchState = "idle"
                        busy = false
                        currentQuestKey = nil
                    end)
                end
            else
                currentQuestKey = nil
                goldenRecoveryKey = nil
            end
        end

        task.wait(SCAN_DELAY)
    end
end)

setStatus("Ready")
