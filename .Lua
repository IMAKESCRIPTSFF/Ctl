–================================================== – QUEST AUTOMATION +
AUTO TAP – DELTA MOBILE – GOLDEN MACHINE: 10 SECOND TIMEOUT – EGG
RECOVERY: 3 MINUTES NONSTOP – AUTO HATCH RECOVERY: 0.1 SECONDS
–==================================================

local Players = game:GetService(“Players”) local ReplicatedStorage =
game:GetService(“ReplicatedStorage”)

local Player = Players.LocalPlayer local PlayerGui =
Player:WaitForChild(“PlayerGui”) local Remotes =
ReplicatedStorage:WaitForChild(“ClimbRemotes”) local Action =
Remotes:WaitForChild(“Action”) local TapRemote =
Remotes:WaitForChild(“Tap”)

– SETTINGS local TAP_DELAY = 0.05 local SCAN_DELAY = 0.35 local
HATCH_CHECK_DELAY = 0.1 local GOLD_TIMEOUT = 10 local
EGG_RECOVERY_DURATION = 180 local MOVE_TIMEOUT = 8

local EGG_POSITION = Vector3.new(34, 4, 130) local GOLD_POSITION =
Vector3.new(14, 3, 152)

– STATE local automation = false local autoTap = false local unloaded =
false local busy = false local currentQuestKey = nil

– Remembers that the 3-minute recovery has already happened – for the
current Golden Machine quest. local goldenRecoveryKey = nil

–================================================== – GUI
–==================================================

local ScreenGui = Instance.new(“ScreenGui”) ScreenGui.Name =
“QuestAutomationGUI” ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true ScreenGui.DisplayOrder = 999999
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Global ScreenGui.Parent =
PlayerGui

local Main = Instance.new(“Frame”) Main.Size = UDim2.new(0, 230, 0, 165)
Main.Position = UDim2.new(0, 18, 0.35, 0) Main.BackgroundColor3 =
Color3.fromRGB(25, 27, 34) Main.BorderSizePixel = 0 Main.Active = true
Main.Draggable = true Main.Parent = ScreenGui Instance.new(“UICorner”,
Main).CornerRadius = UDim.new(0, 10)

local Stroke = Instance.new(“UIStroke”) Stroke.Color =
Color3.fromRGB(75, 85, 105) Stroke.Thickness = 1 Stroke.Parent = Main

local function makeLabel(parent, text, size, position, color) local
label = Instance.new(“TextLabel”) label.Size = size label.Position =
position label.BackgroundTransparency = 1 label.Text = text
label.TextColor3 = color or Color3.fromRGB(235, 235, 240) label.Font =
Enum.Font.Gotham label.TextSize = 12 label.Parent = parent return label
end

local Header = makeLabel( Main, “QUEST AUTOMATION”, UDim2.new(1, -55, 0,
30), UDim2.new(0, 10, 0, 3), Color3.fromRGB(130, 190, 255) ) Header.Font
= Enum.Font.GothamBold

local Close = Instance.new(“TextButton”) Close.Size = UDim2.new(0, 28,
0, 25) Close.Position = UDim2.new(1, -33, 0, 5) Close.Text = “X”
Close.TextColor3 = Color3.fromRGB(255, 120, 120) Close.BackgroundColor3
= Color3.fromRGB(48, 43, 48) Close.Font = Enum.Font.GothamBold
Close.TextSize = 13 Close.Parent = Main Instance.new(“UICorner”,
Close).CornerRadius = UDim.new(0, 6)

local function makeButton(text, y) local button =
Instance.new(“TextButton”) button.Size = UDim2.new(1, -20, 0, 32)
button.Position = UDim2.new(0, 10, 0, y) button.BackgroundColor3 =
Color3.fromRGB(48, 54, 67) button.TextColor3 = Color3.fromRGB(245, 245,
245) button.Text = text button.Font = Enum.Font.GothamBold
button.TextSize = 12 button.Parent = Main Instance.new(“UICorner”,
button).CornerRadius = UDim.new(0, 7) return button end

local QuestButton = makeButton(“QUEST AUTOMATION: OFF”, 40) local
TapButton = makeButton(“AUTO TAP: OFF”, 78) local MinButton =
makeButton(“MINIMIZE”, 116)

local Status = makeLabel( Main, “Status: Idle”, UDim2.new(1, -20, 0,
20), UDim2.new(0, 10, 0, 143), Color3.fromRGB(170, 180, 195) )
Status.TextXAlignment = Enum.TextXAlignment.Left Status.TextSize = 10

local Restore = Instance.new(“TextButton”) Restore.Size = UDim2.new(0,
42, 0, 42) Restore.Position = UDim2.new(0, 18, 0.35, 0) Restore.Text =
“Q” Restore.TextColor3 = Color3.fromRGB(255, 255, 255)
Restore.BackgroundColor3 = Color3.fromRGB(35, 90, 145) Restore.Font =
Enum.Font.GothamBold Restore.TextSize = 18 Restore.Visible = false
Restore.Active = true Restore.Draggable = true Restore.Parent =
ScreenGui Instance.new(“UICorner”, Restore).CornerRadius = UDim.new(1,
0)

local function setStatus(text) if Status and Status.Parent then
Status.Text = “Status:” .. text end end

QuestButton.MouseButton1Click:Connect(function() automation = not
automation QuestButton.Text = “QUEST AUTOMATION:” .. (automation and
“ON” or “OFF”) QuestButton.BackgroundColor3 = automation and
Color3.fromRGB(35, 115, 75) or Color3.fromRGB(48, 54, 67)

    setStatus(automation and "Searching quests" or "Paused")

end)

TapButton.MouseButton1Click:Connect(function() autoTap = not autoTap
TapButton.Text = “AUTO TAP:” .. (autoTap and “ON” or “OFF”)
TapButton.BackgroundColor3 = autoTap and Color3.fromRGB(35, 115, 75) or
Color3.fromRGB(48, 54, 67) end)

MinButton.MouseButton1Click:Connect(function() Main.Visible = false
Restore.Visible = true end)

Restore.MouseButton1Click:Connect(function() Main.Visible = true
Restore.Visible = false end)

Close.MouseButton1Click:Connect(function() unloaded = true automation =
false autoTap = false ScreenGui:Destroy() end)

task.spawn(function() while not unloaded do if ScreenGui.Parent then
ScreenGui.DisplayOrder = 999999 ScreenGui.Enabled = true end
task.wait(1) end end)

–================================================== – MOVEMENT
–==================================================

local function getCharacter() return Player.Character or
Player.CharacterAdded:Wait() end

local function walkTo(position) local character = getCharacter() local
humanoid = character:FindFirstChildOfClass(“Humanoid”)

    if not humanoid then
        return false
    end

    humanoid:MoveTo(position)
    local start = tick()

    while tick() - start < MOVE_TIMEOUT do
        if unloaded or not automation then
            return false
        end

        if (character:GetPivot().Position - position).Magnitude < 4 then
            return true
        end

        task.wait(0.15)
    end

    return true

end

–================================================== – QUEST READING
–==================================================

local function getQuestPlate() local gui =
PlayerGui:FindFirstChild(“ClimbRebirth”) if not gui then return nil end

    local panel = gui:FindFirstChild("RebirthPanel", true)
    if not panel then return nil end

    local inner = panel:FindFirstChild("Inner", true)
    if not inner then return nil end

    local body = inner:FindFirstChild("QuestBody", true)
    if not body then return nil end

    return body:FindFirstChild("Plate", true)

end

local function getSlotInfo(slot) local card =
slot:FindFirstChild(“Card”) if not card then return nil end

    local title = card:FindFirstChild("Title", true)
    local bar = card:FindFirstChild("Bar", true)
    local label = bar and bar:FindFirstChild("Label", true)

    if not title or not label then
        return nil
    end

    return tostring(title.Text or ""), tostring(label.Text or "")

end

local function parseNumber(value) value =
tostring(value):upper():gsub(“,”, ““) local number =
tonumber(value:match(”[%d%.]+“))

    if not number then return nil end

    if value:find("K") then
        number *= 1000
    elseif value:find("M") then
        number *= 1000000
    end

    return number

end

local function getProgress(text) local first, second = text:match(
“([%d%.]+[KkMm]?)%s/%s([%d%.]+[KkMm]?)” )

    if not first or not second then
        return nil, nil
    end

    return parseNumber(first), parseNumber(second)

end

local function findQuest() local plate = getQuestPlate() if not plate
then return nil end

    for id = 1, 3 do
        local slot = plate:FindFirstChild("Quest" .. id)

        if slot and slot.Visible then
            local title, progress = getSlotInfo(slot)

            if title and title ~= "" then
                local lower = title:lower()
                local kind

                if lower:find("rebirth") then
                    kind = "rebirth"
                elseif lower:find("golden") or lower:find("machine") then
                    kind = "golden"
                elseif lower:find("egg") or lower:find("hatch") then
                    kind = "egg"
                end

                if kind then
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
            end
        end
    end

    return nil

end

local function questComplete(quest) return quest and quest.current ~=
nil and quest.required ~= nil and quest.current >= quest.required end

local function claimQuest(id) pcall(function()
Action:InvokeServer(“quest”, id) end) end

local function sameQuest(quest) local latest = findQuest()

    return latest
        and latest.kind == quest.kind
        and latest.id == quest.id
        and latest.title == quest.title

end

local function getQuestKey(quest) return quest.kind .. “” .. quest.id ..
”” .. quest.title end

–================================================== – AUTO HATCH: STOP
BUTTON ONLY –==================================================

local function getStopButton() for _, object in
ipairs(PlayerGui:GetDescendants()) do if object:IsA(“GuiButton”) and
object.Visible then local name = object.Name:lower() local text = “”

            pcall(function()
                text = tostring(object.Text):lower()
            end)

            if name == "stop"
                or name:find("stop")
                or text == "stop" then
                return object
            end
        end
    end

    return nil

end

local function isAutoHatching() return getStopButton() ~= nil end

local function getPurpleAutoButton() local eggCard =
PlayerGui:FindFirstChild(“EggCard”) if not eggCard then return nil end

    local scaler = eggCard:FindFirstChild("Scaler")
    local root = scaler and scaler:FindFirstChild("Root")
    local keys = root and root:FindFirstChild("Keys")
    local auto = keys and keys:FindFirstChild("Auto")
    local button = auto and auto:FindFirstChild("Button")
    local body = button and button:FindFirstChild("Body")

    return body and body:FindFirstChild("Face")

end

local function activateButton(button) if not button then return false
end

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

local function startAutoHatch() if isAutoHatching() then return true end

    local button = getPurpleAutoButton()
    if not button then
        setStatus("Auto button not found")
        return false
    end

    activateButton(button)

    local start = tick()

    while tick() - start < 1 do
        if isAutoHatching() then
            return true
        end
        task.wait(0.05)
    end

    return isAutoHatching()

end

local function stopAutoHatch() local stopButton = getStopButton()

    if stopButton then
        activateButton(stopButton)
    end

end

–================================================== – NONSTOP 3-MINUTE
EGG RECOVERY –==================================================

local function runEggRecovery(goldenKey) setStatus(“Egg recovery: 3
minutes”)

    if not walkTo(EGG_POSITION) then
        return false
    end

    if not automation or unloaded then
        return false
    end

    local recoveryEnd = tick() + EGG_RECOVERY_DURATION

    -- Ignore all quests during this entire loop.
    while automation and not unloaded and tick() < recoveryEnd do

        -- Check every 0.1 seconds.
        -- Missing Stop button means Auto Hatch needs restarting.
        if not isAutoHatching() then
            local button = getPurpleAutoButton()

            if button and not isAutoHatching() then
                activateButton(button)
            end
        end

        local remaining = math.max(0, math.ceil(recoveryEnd - tick()))
        setStatus("Egg recovery: " .. remaining .. "s")

        task.wait(HATCH_CHECK_DELAY)
    end

    if unloaded or not automation then
        return false
    end

    stopAutoHatch()

    -- Remember that this Golden quest already received its recovery.
    goldenRecoveryKey = goldenKey

    setStatus("Recovery finished - retrying Golden")
    return true

end

–================================================== – REBIRTH QUEST
–==================================================

local function handleRebirth(quest) setStatus(“Completing Rebirth”)

    while automation and not unloaded and sameQuest(quest) do
        local latest = findQuest()

        if questComplete(latest) then
            claimQuest(quest.id)
            task.wait(0.5)
            return
        end

        pcall(function()
            Action:InvokeServer("rebirth", 1000)
        end)

        task.wait(0.25)
    end

end

–================================================== – GOLDEN MACHINE
QUEST –==================================================

local function useGoldenMachine() pcall(function() Action:InvokeServer(
“machine”, “golden”, “marshmallow_sheep”, 1 ) end) end

local function handleGolden(quest) local goldenKey = getQuestKey(quest)
local recoveryAlreadyDone = goldenRecoveryKey == goldenKey

    setStatus("Going to Golden Machine")

    if not walkTo(GOLD_POSITION) then
        return
    end

    if not automation or unloaded or not sameQuest(quest) then
        return
    end

    -- If this is the first attempt, enforce the 10-second timeout
    -- measured from when the scanner first noticed the quest.
    if not recoveryAlreadyDone then
        local deadline = quest.seenAt + GOLD_TIMEOUT

        if tick() < deadline then
            setStatus("Using Golden Machine")
            useGoldenMachine()
        end

        while automation and not unloaded and tick() < deadline do
            local latest = findQuest()

            if not latest
                or latest.kind ~= "golden"
                or latest.id ~= quest.id
                or latest.title ~= quest.title then
                return
            end

            if questComplete(latest) then
                setStatus("Golden Quest Complete")
                claimQuest(quest.id)
                goldenRecoveryKey = nil
                return
            end

            task.wait(0.1)
        end

        -- Still not complete after 10 seconds: hatch for 3 minutes.
        local latest = findQuest()

        if latest
            and latest.kind == "golden"
            and latest.id == quest.id
            and not questComplete(latest) then

            local recovered = runEggRecovery(goldenKey)

            if recovered then
                return
            end
        end

        return
    end

    -- Recovery has finished. Retry the Golden Machine quest.
    setStatus("Retrying Golden Machine")
    useGoldenMachine()

    while automation and not unloaded do
        local latest = findQuest()

        if not latest
            or latest.kind ~= "golden"
            or latest.id ~= quest.id
            or latest.title ~= quest.title then
            goldenRecoveryKey = nil
            return
        end

        if questComplete(latest) then
            setStatus("Golden Quest Complete")
            claimQuest(quest.id)
            goldenRecoveryKey = nil
            return
        end

        task.wait(0.25)
    end

end

–================================================== – NORMAL EGG QUEST
–==================================================

local function handleEgg(quest) setStatus(“Going to Egg”)

    if not walkTo(EGG_POSITION) then
        return
    end

    if not automation or unloaded or not sameQuest(quest) then
        return
    end

    setStatus("Auto Hatch Recovery Active")

    while automation and not unloaded do
        local latest = findQuest()

        if not latest
            or latest.kind ~= "egg"
            or latest.id ~= quest.id
            or latest.title ~= quest.title then
            stopAutoHatch()
            break
        end

        if questComplete(latest) then
            setStatus("Egg Quest Complete")
            stopAutoHatch()
            claimQuest(quest.id)
            task.wait(0.5)
            break
        end

        if not isAutoHatching() then
            local button = getPurpleAutoButton()

            if button and not isAutoHatching() then
                activateButton(button)
            end
        end

        task.wait(HATCH_CHECK_DELAY)
    end

    -- No movement to the old wait position.

end

–================================================== – AUTO TAP
–==================================================

task.spawn(function() while not unloaded do if autoTap then
pcall(function() TapRemote:FireServer(4, 1) end) end

        task.wait(TAP_DELAY)
    end

end)

–================================================== – QUEST SCANNER
–==================================================

task.spawn(function() while not unloaded do if automation and not busy
then local quest = findQuest()

            if quest then
                local key = getQuestKey(quest)

                if key ~= currentQuestKey then
                    currentQuestKey = key
                    quest.seenAt = tick()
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

setStatus(“Ready”)
