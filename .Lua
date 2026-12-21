--V15
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")
local Remotes = ReplicatedStorage:WaitForChild("ClimbRemotes")
local Action = Remotes:WaitForChild("Action")
local TapRemote = Remotes:WaitForChild("Tap")

-- PetsWindow.newCount() reports pets added while the inventory UI is closed.
local PetsWindow = nil
pcall(function()
    PetsWindow = require(ReplicatedStorage:WaitForChild("ClimbClient"):WaitForChild("PetsWindow"))
end)

local TAP_DELAY = 0.05
local SCAN_DELAY = 0.35
local HATCH_CHECK_DELAY = 0.1
local GOLD_RETRY_INTERVAL = 1.5
local CLAIM_CHECK_DELAY = 0.15
local INVENTORY_POLL_DELAY = 0.5

-- Golden quest flow settings
local GOLDEN_FAILURES_BEFORE_RECOVERY = 4   -- more than 3 failures -> recovery
local RECOVERY_FREE_TARGET = 50             -- hatch until this many (or fewer) slots are FREE
local GOLD_WAIT_BEFORE_ROLL = 5             -- seconds to wait at the machine before rolling again
local HATCH_FALLBACK_DURATION = 180         -- only used if the inventory counter cannot be read

-- Startup route: quests stay paused until every stop has been visited, in order.
local ROUTE_POSITIONS = {
    Vector3.new(31, 5, 329),
    Vector3.new(-27, 4, 929),
    Vector3.new(2, 8, 1092),
    Vector3.new(-28, 5, 1239),
    Vector3.new(1, 8, 2308),
    Vector3.new(5, 3, 128),
}
local ROUTE_STAY_TIME = 2        -- seconds to stay at each stop
local routeRunning = true        -- quest handling waits while this is true

local EGG_POSITION = Vector3.new(34, 4, 130)
local GOLD_POSITION = Vector3.new(14, 3, 152)

local automation = true
local autoTap = true
local unloaded = false
local busy = false
local currentQuestKey = nil
local selectedGoldenPet = "cupcake_pup"
local cupcakeAutoDeleteEnabled = false
-- Golden Machine rolls consume pets and hand back one, so pets reported by newCount
-- around a roll are not real net additions. Counting is paused until this time.
local inventoryFrozenUntil = 0
-- True after a successful Golden roll: the pet count is an estimate until BagText refreshes.
local inventoryDirty = false

-- DEBUG: list what the game's PetsWindow module exposes, to find a real bag counter.
task.spawn(function()
    task.wait(2)
    if type(PetsWindow) == "table" then
        local names = {}
        for k, v in pairs(PetsWindow) do
            table.insert(names, tostring(k) .. ":" .. type(v))
        end
        table.sort(names)
        warn("SWS DEBUG PetsWindow members:", table.concat(names, ", "))
    else
        warn("SWS DEBUG PetsWindow not loaded")
    end
end)

local inventoryCountCache = nil
local inventoryCapacityCache = nil
local lastDisplayedInventoryCount = nil
local newCountMode = nil -- "delta" or "cumulative", detected from two immediate reads
local lastCumulativeNewCount = 0

--// SWS HUB GUI (explicit ZIndex + layered dark theme)
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SWS_HUB_QuestAutomation"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 999999
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Global

local guiParent = nil
pcall(function()
    if typeof(gethui) == "function" then
        guiParent = gethui()
    end
end)
if not guiParent then
    pcall(function()
        guiParent = game:GetService("CoreGui")
    end)
end
if not guiParent then
    guiParent = PlayerGui
end

local parented = pcall(function()
    ScreenGui.Parent = guiParent
end)
if not parented or not ScreenGui.Parent then
    ScreenGui.Parent = PlayerGui
end

local function addCorner(object, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius or 8)
    corner.Parent = object
    return corner
end

local function addStroke(object, color, thickness, transparency)
    local stroke = Instance.new("UIStroke")
    stroke.Color = color or Color3.fromRGB(235, 240, 255)
    stroke.Thickness = thickness or 1
    stroke.Transparency = transparency or 0
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = object
    return stroke
end

local Main = Instance.new("Frame")
Main.Name = "Main"
Main.Size = UDim2.fromOffset(290, 286)
Main.AnchorPoint = Vector2.new(0.5, 0.5)
Main.Position = UDim2.fromScale(0.5, 0.5)
Main.BackgroundColor3 = Color3.fromRGB(10, 11, 15)
Main.BackgroundTransparency = 0
Main.BorderSizePixel = 0
Main.Active = true
Main.Draggable = true
Main.ZIndex = 1
Main.Parent = ScreenGui
addCorner(Main, 12)
addStroke(Main, Color3.fromRGB(105, 115, 135), 1.2, 0.08)

local MainGradient = Instance.new("UIGradient")
MainGradient.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(20, 22, 29)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(7, 8, 11))
})
MainGradient.Rotation = 90
MainGradient.Parent = Main

local Accent = Instance.new("Frame")
Accent.Name = "TopAccent"
Accent.Size = UDim2.new(1, -24, 0, 2)
Accent.Position = UDim2.fromOffset(12, 39)
Accent.BackgroundColor3 = Color3.fromRGB(235, 240, 250)
Accent.BorderSizePixel = 0
Accent.ZIndex = 2
Accent.Parent = Main
addCorner(Accent, 2)

local Header = Instance.new("TextLabel")
Header.Name = "Header"
Header.Size = UDim2.new(1, -86, 0, 32)
Header.Position = UDim2.fromOffset(14, 5)
Header.BackgroundTransparency = 1
Header.Text = "SWS HUB"
Header.TextColor3 = Color3.fromRGB(250, 250, 255)
Header.Font = Enum.Font.GothamBlack
Header.TextSize = 19
Header.TextXAlignment = Enum.TextXAlignment.Left
Header.ZIndex = 3
Header.Parent = Main

local HeaderSub = Instance.new("TextLabel")
HeaderSub.Size = UDim2.new(1, -100, 0, 16)
HeaderSub.Position = UDim2.fromOffset(15, 23)
HeaderSub.BackgroundTransparency = 1
HeaderSub.Text = "QUEST + CUPCAKE AUTOMATION"
HeaderSub.TextColor3 = Color3.fromRGB(145, 153, 170)
HeaderSub.Font = Enum.Font.GothamMedium
HeaderSub.TextSize = 8
HeaderSub.TextXAlignment = Enum.TextXAlignment.Left
HeaderSub.ZIndex = 3
HeaderSub.Parent = Main

local Close = Instance.new("TextButton")
Close.Name = "Unload"
Close.Size = UDim2.fromOffset(28, 26)
Close.Position = UDim2.new(1, -39, 0, 8)
Close.BackgroundColor3 = Color3.fromRGB(43, 24, 29)
Close.BorderSizePixel = 0
Close.Text = "×"
Close.TextColor3 = Color3.fromRGB(255, 125, 135)
Close.Font = Enum.Font.GothamBold
Close.TextSize = 19
Close.AutoButtonColor = true
Close.ZIndex = 4
Close.Parent = Main
addCorner(Close, 7)

local function makeLabel(parent, text, size, position, color)
    local label = Instance.new("TextLabel")
    label.Size = size
    label.Position = position
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = color or Color3.fromRGB(235, 235, 240)
    label.Font = Enum.Font.Gotham
    label.TextSize = 12
    label.ZIndex = 4
    label.Parent = parent
    return label
end

local function makeButton(text, y)
    local button = Instance.new("TextButton")
    button.Size = UDim2.new(1, -28, 0, 36)
    button.Position = UDim2.new(0, 14, 0, y)
    button.BackgroundColor3 = Color3.fromRGB(30, 33, 42)
    button.BorderSizePixel = 0
    button.TextColor3 = Color3.fromRGB(245, 246, 250)
    button.Text = text
    button.Font = Enum.Font.GothamBold
    button.TextSize = 11
    button.AutoButtonColor = true
    button.ZIndex = 4
    button.Parent = Main
    addCorner(button, 8)
    addStroke(button, Color3.fromRGB(75, 82, 99), 1, 0.35)
    return button
end

local ON_COLOR = Color3.fromRGB(24, 75, 53)
local OFF_COLOR = Color3.fromRGB(48, 54, 67)

local QuestButton = makeButton("QUEST AUTOMATION: ON", 53)
local TapButton = makeButton("AUTO TAP: ON", 96)
QuestButton.BackgroundColor3 = ON_COLOR
TapButton.BackgroundColor3 = ON_COLOR
local PetButton = makeButton("GOLDEN PET: cupcake_pup", 139)
local MinButton = makeButton("MINIMIZE HUB", 182)

local StatusPanel = Instance.new("Frame")
StatusPanel.Size = UDim2.new(1, -28, 0, 25)
StatusPanel.Position = UDim2.new(0, 14, 1, -36)
StatusPanel.BackgroundColor3 = Color3.fromRGB(17, 19, 25)
StatusPanel.BorderSizePixel = 0
StatusPanel.ZIndex = 3
StatusPanel.Parent = Main
addCorner(StatusPanel, 6)

local Status = makeLabel(StatusPanel, "Status: Idle", UDim2.new(1, -14, 1, 0), UDim2.fromOffset(7, 0), Color3.fromRGB(180, 190, 207))
Status.TextXAlignment = Enum.TextXAlignment.Left
Status.TextSize = 9
Status.TextTruncate = Enum.TextTruncate.AtEnd
Status.ZIndex = 4

local InventoryDisplay = makeLabel(
    Main,
    "INVENTORY: --/--  |  FREE: --",
    UDim2.new(1, -28, 0, 22),
    UDim2.fromOffset(14, 220),
    Color3.fromRGB(245, 247, 252)
)
InventoryDisplay.Font = Enum.Font.GothamBold
InventoryDisplay.TextSize = 11
InventoryDisplay.TextXAlignment = Enum.TextXAlignment.Center

local PetPage = Instance.new("Frame")
PetPage.Name = "PetSelection"
PetPage.Size = UDim2.fromOffset(250, 150)
PetPage.AnchorPoint = Vector2.new(0.5, 0.5)
PetPage.Position = UDim2.fromScale(0.5, 0.5)
PetPage.BackgroundColor3 = Color3.fromRGB(11, 12, 16)
PetPage.BorderSizePixel = 0
PetPage.Visible = false
PetPage.ZIndex = 20
PetPage.Active = true
PetPage.Draggable = true
PetPage.Parent = ScreenGui
addCorner(PetPage, 11)
addStroke(PetPage, Color3.fromRGB(115, 125, 145), 1.2, 0.05)

local PetTitle = makeLabel(PetPage, "SELECT GOLDEN MACHINE PET", UDim2.new(1, -20, 0, 28), UDim2.fromOffset(10, 8), Color3.fromRGB(245, 247, 252))
PetTitle.Font = Enum.Font.GothamBold
PetTitle.TextSize = 11
PetTitle.ZIndex = 21

local function makePetOption(text, petId, y)
    local option = Instance.new("TextButton")
    option.Size = UDim2.new(1, -24, 0, 38)
    option.Position = UDim2.new(0, 12, 0, y)
    option.BackgroundColor3 = Color3.fromRGB(31, 35, 44)
    option.BorderSizePixel = 0
    option.TextColor3 = Color3.fromRGB(245, 245, 250)
    option.Text = text
    option.Font = Enum.Font.GothamBold
    option.TextSize = 11
    option.AutoButtonColor = true
    option.ZIndex = 21
    option.Parent = PetPage
    addCorner(option, 7)
    addStroke(option, Color3.fromRGB(80, 88, 105), 1, 0.4)
    option.MouseButton1Click:Connect(function()
        selectedGoldenPet = petId
        PetButton.Text = "GOLDEN PET: " .. selectedGoldenPet
        PetPage.Visible = false
    end)
    return option
end

makePetOption("CUPCAKE PUP", "cupcake_pup", 43)
makePetOption("MARSHMALLOW SHEEP", "marshmallow_sheep", 88)

local Restore = Instance.new("TextButton")
Restore.Name = "RestoreHub"
Restore.Size = UDim2.fromOffset(48, 48)
Restore.AnchorPoint = Vector2.new(0.5, 0.5)
Restore.Position = UDim2.fromScale(0.5, 0.5)
Restore.BackgroundColor3 = Color3.fromRGB(12, 14, 19)
Restore.BorderSizePixel = 0
Restore.Text = "SWS"
Restore.TextColor3 = Color3.fromRGB(255, 255, 255)
Restore.Font = Enum.Font.GothamBlack
Restore.TextSize = 12
Restore.Visible = false
Restore.Active = true
Restore.Draggable = true
Restore.ZIndex = 30
Restore.Parent = ScreenGui
addCorner(Restore, 14)
addStroke(Restore, Color3.fromRGB(225, 230, 242), 1.2, 0.1)

local function setStatus(text)
    if Status and Status.Parent then
        Status.Text = "Status: " .. text
    end
end

--// AUTO-DELETE SETTINGS
-- Two modes only:
--   COLLECT mode (enabled = false): regular Uncommon is NOT auto-deleted,
--                                   Gold/Rainbow ("gr") of the pets IS auto-deleted.
--   DELETE  mode (enabled = true) : regular Uncommon AND Gold/Rainbow are auto-deleted.
local function buildAutoVar()
    return {
        crown_corgi = "gr",
        lolli_llama = "gr",
        summit_goat = "gr",
        candy_unicorn = "gr",
        king_leo = "gr",
        champion_rhino = "gr",
        monarch_bear = "gr",
        gummy_bear = "gr",
        summit_dragon = "gr",
        marshmallow_sheep = "gr",
        cupcake_pup = "gr"
    }
end

local function sendCupcakeSettings(includeCupcakePup, includeRegularCupcakes)
    local autoDelete = {
        Epic = true,
        Legendary = true,
        Common = true,
        Rare = true
    }

    if includeRegularCupcakes then
        autoDelete.Uncommon = true
    end

    local autoVar = buildAutoVar()
    if not includeCupcakePup then
        autoVar.cupcake_pup = nil
    end

    local settings = {
        others = false,
        uiScale = 72,
        autoAmt = 6,
        tradeReq = "friends",
        sfx = false,
        fx = false,
        autoVar = autoVar,
        autoDelete = autoDelete,
        aura = true,
        clickIcons = true,
        music = false,
        starterPop = 1,
        rankLabel = true
    }

    local ok, result = pcall(function()
        return Action:InvokeServer("settings", settings)
    end)

    if not ok then
        warn("SWS HUB settings error:", result)
        return false
    end

    return true
end

local function setCupcakeAutoDelete(enabled)
    if enabled == true then
        -- Regular Uncommon + Gold/Rainbow both auto-deleted.
        if not sendCupcakeSettings(true, true) then
            return false
        end
    else
        -- Clear the cupcake_pup rule first, then put Gold/Rainbow back while
        -- leaving regular Uncommon OUT of auto-delete.
        sendCupcakeSettings(false, false)
        if not sendCupcakeSettings(true, false) then
            return false
        end
    end

    cupcakeAutoDeleteEnabled = enabled == true
    if cupcakeAutoDeleteEnabled then
        setStatus("Auto-delete: regular ON | Gold/Rainbow ON")
    else
        setStatus("Auto-delete: regular OFF | Gold/Rainbow ON")
    end
    return true
end

-- Retries the settings remote a few times before giving up.
local function applyAutoDelete(enabled)
    for _ = 1, 3 do
        if unloaded or not automation then return false end
        if setCupcakeAutoDelete(enabled) then return true end
        task.wait(0.5)
    end
    setStatus("Could not change auto-delete settings")
    return false
end

--// INVENTORY COUNTER
local function findInventoryGrid()
    local petsGui = PlayerGui:FindFirstChild("Win_Pets")
    local holder = petsGui and petsGui:FindFirstChild("Holder")
    local rest = holder and holder:FindFirstChild("Rest")
    local window = rest and rest:FindFirstChild("Window")
    local body = window and window:FindFirstChild("Body")
    local left = body and body:FindFirstChild("Left")
    local gridPanel = left and left:FindFirstChild("GridPanel")
    local grid = gridPanel and gridPanel:FindFirstChild("Grid")
    return grid, left
end

local function readRegularCupcakeCount()
    local grid = findInventoryGrid()
    if not grid then return nil end

    for _, card in ipairs(grid:GetChildren()) do
        if card.Name == "Card_cupcake_pup" then
            for _, item in ipairs(card:GetDescendants()) do
                if item:IsA("TextLabel") or item:IsA("TextButton") then
                    local value = tostring(item.Text or "")
                    local count = value:match("[xX]%s*(%d+)") or value:match("(%d+)%s*[xX]")
                    if count then
                        return tonumber(count)
                    end
                end
            end
        end
    end

    return nil
end

local function readDisplayedInventoryCapacity()
    local petsGui = PlayerGui:FindFirstChild("Win_Pets")
    local holder = petsGui and petsGui:FindFirstChild("Holder")
    local rest = holder and holder:FindFirstChild("Rest")
    local window = rest and rest:FindFirstChild("Window")
    local body = window and window:FindFirstChild("Body")
    local left = body and body:FindFirstChild("Left")
    if not left then return nil, nil end

    local bottom = left:FindFirstChild("Bottom")
    local info = bottom and bottom:FindFirstChild("Info")
    local bagChip = info and info:FindFirstChild("BagChip")
    local bagText = bagChip and bagChip:FindFirstChild("BagText")
    if not bagText then
        bagText = left:FindFirstChild("BagText", true)
    end
    if not bagText or not (bagText:IsA("TextLabel") or bagText:IsA("TextButton")) then
        return nil, nil
    end

    local current, maximum = tostring(bagText.Text or ""):match("(%d+)%s*/%s*(%d+)")
    current, maximum = tonumber(current), tonumber(maximum)
    if not current or not maximum or maximum <= 0 or current > maximum then
        return nil, nil
    end
    return current, maximum
end

local function readNewPetCount()
    if not PetsWindow or type(PetsWindow.newCount) ~= "function" then
        return nil
    end

    local ok, value = pcall(PetsWindow.newCount)
    if not ok then return nil end

    value = tonumber(value)
    if not value then return nil end
    return math.max(0, math.floor(value))
end

-- Adds up every pet card in the inventory grid (stacks show "x123"; a card with no
-- number counts as 1). Returns nil if the grid is not there or looks unreadable.
local gridTrusted = false
local lastGridTotal = nil
local gridMismatchPrints = 0

local function readGridTotal()
    local grid = findInventoryGrid()
    if not grid then return nil end

    local total, cards = 0, 0
    for _, card in ipairs(grid:GetChildren()) do
        if card.Name:sub(1, 5) == "Card_" then
            cards += 1
            local amount = 1
            for _, item in ipairs(card:GetDescendants()) do
                if item:IsA("TextLabel") or item:IsA("TextButton") then
                    local value = tostring(item.Text or "")
                    local count = value:match("^[xX]%s*(%d+)$") or value:match("^(%d+)%s*[xX]$")
                    if count then
                        amount = tonumber(count) or 1
                        break
                    end
                end
            end
            total += amount
        end
    end

    if cards == 0 then return nil end
    return total
end

local function pollInventoryCounter()
    -- BagText is the baseline whenever the game refreshes it; newCount is
    -- interpreted as either a per-poll delta or a cumulative pending count so
    -- it is never added twice.
    local displayedCount, displayedCapacity = readDisplayedInventoryCapacity()
    local displayWasRefreshed = false

    if displayedCapacity then
        inventoryCapacityCache = displayedCapacity
    end

    if inventoryCountCache == nil and displayedCount ~= nil then
        inventoryCountCache = displayedCount
        lastDisplayedInventoryCount = displayedCount
    elseif displayedCount ~= nil and lastDisplayedInventoryCount ~= nil
        and displayedCount ~= lastDisplayedInventoryCount then
        inventoryCountCache = displayedCount
        lastDisplayedInventoryCount = displayedCount
        lastCumulativeNewCount = 0
        displayWasRefreshed = true
        inventoryDirty = false
    end

    -- Real count from the inventory grid. Trusted only after it has matched the game's
    -- own bag number once, so a filtered or partial grid can never corrupt the count.
    local gridTotal = readGridTotal()
    if gridTotal ~= nil then
        if not gridTrusted and displayedCount ~= nil then
            if gridTotal == displayedCount then
                gridTrusted = true
            elseif gridMismatchPrints < 3 then
                gridMismatchPrints += 1
                warn("SWS DEBUG grid total", gridTotal, "does not match BagText", displayedCount)
            end
        end

        if gridTrusted and gridTotal ~= lastGridTotal
            and (not inventoryCapacityCache or gridTotal <= inventoryCapacityCache) then
            lastGridTotal = gridTotal
            inventoryCountCache = gridTotal
            lastCumulativeNewCount = readNewPetCount() or 0
            displayWasRefreshed = true
            inventoryDirty = false
        end
    end

    local newPets = readNewPetCount()
    if displayWasRefreshed then
        lastCumulativeNewCount = newPets or 0
    elseif newPets ~= nil and inventoryCountCache ~= nil
        and (cupcakeAutoDeleteEnabled or tick() < inventoryFrozenUntil) then
        -- Auto-delete ON (Egg quest), or a Golden Machine roll just happened: these
        -- pets are not net additions. Don't add them, but keep the cumulative
        -- baseline in sync so nothing is double counted afterwards.
        lastCumulativeNewCount = newPets
    elseif newPets ~= nil and inventoryCountCache ~= nil then
        if newCountMode == nil and newPets > 0 then
            local secondRead = readNewPetCount()
            if secondRead == 0 then
                newCountMode = "delta"
                inventoryCountCache += newPets
            elseif secondRead ~= nil and secondRead >= newPets then
                newCountMode = "cumulative"
                inventoryCountCache += secondRead
                lastCumulativeNewCount = secondRead
            else
                newCountMode = "delta"
                inventoryCountCache += newPets + (secondRead or 0)
            end
        elseif newCountMode == "delta" then
            inventoryCountCache += newPets
        elseif newCountMode == "cumulative" then
            if newPets >= lastCumulativeNewCount then
                inventoryCountCache += newPets - lastCumulativeNewCount
            else
                inventoryCountCache += newPets
            end
            lastCumulativeNewCount = newPets
        end
    end

    if inventoryCapacityCache and inventoryCountCache then
        inventoryCountCache = math.clamp(inventoryCountCache, 0, inventoryCapacityCache)
    end
end

-- Returns (used, free) or (nil, nil) if the counter is not readable yet.
local function readInventoryCapacity()
    if inventoryCountCache == nil or inventoryCapacityCache == nil then
        local current, maximum = readDisplayedInventoryCapacity()
        if current ~= nil and maximum ~= nil then
            inventoryCountCache = current
            inventoryCapacityCache = maximum
            lastDisplayedInventoryCount = current
        end
    end

    if inventoryCountCache == nil or inventoryCapacityCache == nil then
        return nil, nil
    end

    return inventoryCountCache, inventoryCapacityCache - inventoryCountCache
end

--// MOVEMENT
local function teleportToPosition(position, statusText)
    local character = Player.Character or Player.CharacterAdded:Wait()
    if not character or unloaded or not automation then return false end
    local root = character:FindFirstChild("HumanoidRootPart") or character:WaitForChild("HumanoidRootPart", 10)
    if not root or not root.Parent then return false end
    local target = CFrame.new(position + Vector3.new(0, 3, 0))
    pcall(function() character:PivotTo(target) end)
    pcall(function() root.CFrame = target end)
    if root.Parent then
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end
    task.wait(0.4)
    local arrived = root.Parent and (root.Position - target.Position).Magnitude <= 12
    if arrived and statusText then setStatus(statusText) end
    return arrived == true
end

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

-- Teleport first, fall back to walking.
local function goTo(position, label)
    if unloaded or not automation then return false end
    if label then setStatus(label) end
    if teleportToPosition(position) then return true end
    return walkTo(position)
end

task.spawn(function()
    -- Runs in its own thread so it can never block startup.
    -- 1) Visit every route position in order while quests are paused.
    for index, position in ipairs(ROUTE_POSITIONS) do
        if unloaded or not automation then break end
        setStatus(string.format("Route %d/%d - teleporting", index, #ROUTE_POSITIONS))

        local arrived = false
        for _ = 1, 3 do
            if unloaded or not automation then break end
            if teleportToPosition(position) then
                arrived = true
                break
            end
            task.wait(0.5)
        end

        if arrived then
            setStatus(string.format("Route %d/%d - waiting %ds", index, #ROUTE_POSITIONS, ROUTE_STAY_TIME))
            task.wait(ROUTE_STAY_TIME)
        else
            setStatus(string.format("Route %d/%d - teleport blocked, skipping", index, #ROUTE_POSITIONS))
            task.wait(1)
        end
    end

    -- 2) Route finished: go to the Egg like before, then let the quests run.
    if not unloaded and automation then
        local ok = goTo(EGG_POSITION, "Route done - teleporting to Egg")
        if ok then setStatus("Route done - quests resuming") end
    end
    routeRunning = false
end)

--// BUTTON HANDLERS
QuestButton.MouseButton1Click:Connect(function()
    automation = not automation
    QuestButton.Text = "QUEST AUTOMATION: " .. (automation and "ON" or "OFF")
    QuestButton.BackgroundColor3 = automation and ON_COLOR or OFF_COLOR
    setStatus(automation and "Searching quests" or "Paused")
end)

TapButton.MouseButton1Click:Connect(function()
    autoTap = not autoTap
    TapButton.Text = "AUTO TAP: " .. (autoTap and "ON" or "OFF")
    TapButton.BackgroundColor3 = autoTap and ON_COLOR or OFF_COLOR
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
    ScreenGui:Destroy()
end)

-- Inventory display (display only; it does not touch any settings).
task.spawn(function()
    while not unloaded do
        pollInventoryCounter()
        local current, free = readInventoryCapacity()
        if current == nil or free == nil then
            InventoryDisplay.Text = "INVENTORY: WAITING FOR COUNTER"
        else
            InventoryDisplay.Text = string.format(
                (inventoryDirty and "~INVENTORY: %d/%d  |  FREE: %d (open Pets)" or "INVENTORY: %d/%d  |  FREE: %d"),
                current,
                current + free,
                free
            )
        end
        task.wait(INVENTORY_POLL_DELAY)
    end
end)

task.spawn(function()
    while not unloaded do
        if ScreenGui.Parent then
            ScreenGui.DisplayOrder = 999999
            ScreenGui.Enabled = true
        end
        task.wait(1)
    end
end)

--// QUEST READING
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

    -- Golden quests take priority.
    for id = 1, 3 do
        local quest = makeQuestFromSlot(plate:FindFirstChild("Quest" .. id), id)
        if quest and quest.kind == "golden" then return quest end
    end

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
    if claim and claim:IsA("GuiButton") then return claim end
    return nil
end

local function isQuestClaimable(quest)
    if not quest then return false end
    local claim = getQuestClaimButton(quest)
    if claim then return claim.Visible and claim.Active end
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
            pcall(function() Action:InvokeServer("quest", latest.id) end)
        elseif questComplete(latest) then
            attempt += 1
            setStatus("Retrying " .. latest.kind .. " claim - " .. attempt)
            pcall(function() Action:InvokeServer("quest", latest.id) end)
        else
            setStatus("Waiting for " .. latest.kind .. " claim")
            return false
        end
        task.wait(CLAIM_CHECK_DELAY)
    end
    return false
end

--// AUTO HATCH
local function getStopButton()
    local eggCard = PlayerGui:FindFirstChild("EggCard")
    if not eggCard then return nil end
    for _, object in ipairs(eggCard:GetDescendants()) do
        if object:IsA("GuiButton") and object.Visible then
            local name = object.Name:lower()
            local text = ""
            pcall(function() text = tostring(object.Text):lower() end)
            if name == "stop" or name:find("stop") or text == "stop" then return object end
        end
    end
    return nil
end

-- Hatching: instead of the game's Auto button, spam the Y key while standing at the Egg.
local VirtualInputManager = nil
pcall(function()
    VirtualInputManager = game:GetService("VirtualInputManager")
end)

local HATCH_KEY = Enum.KeyCode.Y
local HATCH_KEY_DELAY = 0.1       -- seconds between Y presses
local HATCH_NEAR_DISTANCE = 40    -- only press Y when this close to the Egg position
local ySpamActive = false
local ySpamThreadRunning = false

local function pressHatchKey()
    local sent = false
    if VirtualInputManager then
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, HATCH_KEY, false, game)
            VirtualInputManager:SendKeyEvent(false, HATCH_KEY, false, game)
            sent = true
        end)
    end
    if not sent and type(keypress) == "function" and type(keyrelease) == "function" then
        pcall(function()
            keypress(0x59)
            keyrelease(0x59)
            sent = true
        end)
    end
    return sent
end

local function isNearEgg()
    local character = Player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    return root ~= nil and (root.Position - EGG_POSITION).Magnitude <= HATCH_NEAR_DISTANCE
end

local function isAutoHatching()
    return ySpamActive
end

local function startAutoHatch()
    if unloaded or not automation then return false end
    ySpamActive = true

    if not ySpamThreadRunning then
        ySpamThreadRunning = true
        task.spawn(function()
            while ySpamActive and not unloaded and automation do
                if isNearEgg() then
                    pressHatchKey()
                end
                task.wait(HATCH_KEY_DELAY)
            end
            ySpamActive = false
            ySpamThreadRunning = false
        end)
    end

    return true
end

local function stopAutoHatch()
    ySpamActive = false
    return true
end

--// REBIRTH QUEST
local function handleRebirth(quest)
    setStatus("Completing Rebirth")
    while automation and not unloaded and sameQuest(quest) do
        local latest = findQuestById(quest.id)
        if questComplete(latest) or isQuestClaimable(latest) then
            claimQuestUntilConfirmed(quest)
            return
        end
        if latest and latest.current ~= nil and latest.required ~= nil then
            local remainingRebirths = math.max(1, math.ceil(latest.required - latest.current))
            pcall(function() Action:InvokeServer("rebirth", remainingRebirths) end)
        else
            setStatus("Reading Rebirth quest amount")
        end
        task.wait(0.25)
    end
end

--// GOLDEN QUEST
local function useGoldenMachine()
    -- Pause inventory counting until the roll result has had time to arrive.
    inventoryFrozenUntil = tick() + 4
    -- Don't let a slow server response block the retry loop.
    task.spawn(function()
        local ok, result = pcall(function()
            return Action:InvokeServer("machine", "golden", selectedGoldenPet, 1)
        end)
        -- The server returns true on a successful roll and false on a failed one.
        -- A success consumes an unknown number of pets, so the estimate is no longer
        -- exact until the game refreshes its own bag text.
        if ok and result == true then
            inventoryDirty = true
            inventoryFrozenUntil = tick() + 4
            -- Evens out the known off-by-one: count +1 for each successful roll.
            if inventoryCountCache ~= nil then
                inventoryCountCache += 1
                if inventoryCapacityCache then
                    inventoryCountCache = math.min(inventoryCountCache, inventoryCapacityCache)
                end
            end
        end
    end)
end

-- Returns "changed" (quest gone/replaced), "done" (completed + claimed) or nil (still in progress).
local function goldenStatus(quest, key)
    local latest = findQuestById(quest.id)
    if not latest or latest.kind ~= "golden" or getQuestKey(latest) ~= key then
        return "changed"
    end
    if isQuestClaimable(latest) or questComplete(latest) then
        setStatus("Golden quest complete - claiming")
        claimQuestUntilConfirmed(latest)
        return "done"
    end
    return nil
end

-- Rolls the Golden Machine up to `attempts` times, waiting GOLD_RETRY_INTERVAL after each.
-- Returns "done"/"changed" if the quest finished or changed, "stopped" if the script was
-- turned off, or nil if every attempt failed.
local function tryGoldenRolls(quest, key, attempts, label)
    for attempt = 1, attempts do
        if not automation or unloaded then return "stopped" end

        setStatus(string.format("%s %d/%d", label, attempt, attempts))
        useGoldenMachine()

        local deadline = tick() + GOLD_RETRY_INTERVAL
        while automation and not unloaded and tick() < deadline do
            local result = goldenStatus(quest, key)
            if result then return result end
            task.wait(0.1)
        end

        local result = goldenStatus(quest, key)
        if result then return result end
    end
    if not automation or unloaded then return "stopped" end
    return nil
end

-- RECOVERY: go to the Egg and hatch (regular Uncommon NOT auto-deleted) until only
-- RECOVERY_FREE_TARGET slots are free. Returns "target", "done", "changed" or "stopped".
local function hatchUntilFreeTarget(quest, key)
    if not goTo(EGG_POSITION, "Recovery: moving to Egg") then
        return "stopped"
    end

    pollInventoryCounter()
    startAutoHatch()

    local fallbackEnd = tick() + HATCH_FALLBACK_DURATION

    while automation and not unloaded do
        pollInventoryCounter()

        local result = goldenStatus(quest, key)
        if result then
            stopAutoHatch()
            return result
        end

        local _, free = readInventoryCapacity()
        if free ~= nil and free <= RECOVERY_FREE_TARGET then
            stopAutoHatch()
            return "target"
        end
        if free == nil and tick() >= fallbackEnd then
            -- Counter unreadable: fall back to a timer so we don't hatch forever.
            stopAutoHatch()
            return "target"
        end

        if not isAutoHatching() then
            startAutoHatch()
        end

        local count = readRegularCupcakeCount()
        local countText = count ~= nil and (" | Regular pups: " .. count) or ""
        local freeText = free ~= nil and (" | Free: " .. free .. "/" .. RECOVERY_FREE_TARGET) or " | Free: reading"
        setStatus("Recovery hatching" .. countText .. freeText)

        task.wait(HATCH_CHECK_DELAY)
    end

    stopAutoHatch()
    return "stopped"
end

local function handleGolden(quest)
    local key = getQuestKey(quest)

    if not goTo(GOLD_POSITION, "Going to Golden Machine") then return end
    if goldenStatus(quest, key) then return end

    -- Step 1: normal tries. 4 failures (more than 3) -> recovery.
    local result = tryGoldenRolls(quest, key, GOLDEN_FAILURES_BEFORE_RECOVERY, "Golden attempt")
    if result then return end

    -- Step 2: regular Uncommon OUT of auto-delete, Gold/Rainbow back IN.
    setStatus("Golden failed 4x - regular Uncommon OFF, Gold/Rainbow ON")
    if not applyAutoDelete(false) then
        task.wait(2)
        return
    end

    -- Step 3: go to the Egg and hatch until only 250 slots are free.
    result = hatchUntilFreeTarget(quest, key)
    if result ~= "target" then return end

    -- Step 4: back to the Golden Machine, wait 5 seconds, then keep rolling the quest.
    if not goTo(GOLD_POSITION, "Recovery done - returning to Golden Machine") then return end

    setStatus("At Golden Machine - waiting " .. GOLD_WAIT_BEFORE_ROLL .. " seconds")
    local waitEnd = tick() + GOLD_WAIT_BEFORE_ROLL
    while automation and not unloaded and tick() < waitEnd do
        local r = goldenStatus(quest, key)
        if r then return end
        task.wait(0.1)
    end

    while automation and not unloaded do
        result = tryGoldenRolls(quest, key, 1, "Golden roll after recovery")
        if result then return end
    end
end

--// EGG QUEST
local function handleEgg(quest)
    if not automation or unloaded or not sameQuest(quest) then return end

    -- Egg quest: regular Uncommon + Gold/Rainbow all auto-deleted so the bag doesn't fill.
    setStatus("Egg quest - enabling auto-delete (regular + Gold/Rainbow)")
    if not applyAutoDelete(true) then
        setStatus("Auto-delete settings failed - not starting Egg")
        task.wait(2)
        return
    end

    if not goTo(EGG_POSITION, "Moving to Egg") then return end
    if not automation or unloaded or not sameQuest(quest) then return end

    local function finishHatching(reason)
        stopAutoHatch()
        local stopDeadline = tick() + 2
        while isAutoHatching() and tick() < stopDeadline do
            task.wait(0.1)
        end
        if isAutoHatching() then
            setStatus(reason .. " - stop not confirmed; check Auto Hatch")
        else
            setStatus(reason)
        end
    end

    pollInventoryCounter()
    if not isAutoHatching() then
        startAutoHatch()
    end

    while automation and not unloaded do
        pollInventoryCounter()

        local latest = findQuestById(quest.id)
        if not latest or latest.kind ~= "egg" or latest.title ~= quest.title then
            finishHatching("Egg quest changed")
            break
        end

        if isQuestClaimable(latest) or questComplete(latest) then
            finishHatching("Egg quest complete")
            claimQuestUntilConfirmed(quest)
            break
        end

        local _, free = readInventoryCapacity()
        local count = readRegularCupcakeCount()
        local countText = count ~= nil and (" | Regular pups: " .. count) or ""
        local freeText = free ~= nil and (" | Free: " .. free) or " | Free: reading"

        if not isAutoHatching() then
            setStatus("Auto Hatch stopped - restarting" .. freeText)
            startAutoHatch()
        else
            setStatus("Hatching" .. countText .. freeText .. " | Auto-delete ON")
        end

        task.wait(HATCH_CHECK_DELAY)
    end

    if unloaded or not automation then
        stopAutoHatch()
    end
end

--// BACKGROUND LOOPS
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
                pcall(function() Action:InvokeServer("quest", id) end)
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
            pcall(function() TapRemote:FireServer(4, 1) end)
        end
        task.wait(TAP_DELAY)
    end
end)

task.spawn(function()
    while not unloaded do
        if automation and not busy and not routeRunning then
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
                        busy = false
                        currentQuestKey = nil
                    end)
                end
            else
                currentQuestKey = nil
            end
        end
        task.wait(SCAN_DELAY)
    end
end)

setStatus("SWS HUB ready")
