-- TSB Garou Auto Combo (mobile): press skill 2 yourself, script runs the rest.
-- Not tested against a live TSB build. Input is simulated, no game remotes are touched.

local Players = game:GetService("Players")
local VIM = game:GetService("VirtualInputManager")
local UIS = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

----------------------------------------------------------------
-- CONFIG
----------------------------------------------------------------
-- Pixel positions of YOUR on-screen buttons. nil = that part is skipped.
local M1_POS = nil     -- Vector2.new(x, y)  (nil = screen center)
local DASH_POS = nil   -- Vector2.new(x, y)  (nil = dash steps skipped)

-- How the script notices that YOU pressed skill 2:
--  * keyboard/controller-style key event (works if your setup fires KeyCode.Two)
--  * a tap inside SKILL2_RECT (needed on most mobile layouts, where skill 2 is a screen button)
local TRIGGER_KEY = Enum.KeyCode.Two
local SKILL2_RECT = nil -- { x = 0, y = 0, w = 0, h = 0 } in pixels, nil = touch trigger off

-- Turn on to show the position of your last tap, so you can measure the
-- button coordinates above. Turn it back off afterwards.
local CALIBRATE = false

local START_DELAY = 0.30 -- wait after your skill 2 before the follow-up starts
local COOLDOWN = 1.0     -- minimum seconds between auto combos (must be > 0)

-- Steps that run AFTER your skill 2. Order, cancel windows and timings are
-- ASSUMPTIONS, not verified on TSB. Tune the waits to your ping.
-- "m1": taps M1 `count` times, `gap` apart | "key": presses a key for `hold`
-- "tap": taps DASH_POS when pos = "dash" | `wait`: pause after the step
local COMBO_AFTER_2 = {
    { type = "tap", pos = "dash",                           wait = 0.12 },
    { type = "m1",  count = 2, gap = 0.15, wait = 0.05 },
    { type = "key", key = Enum.KeyCode.One,   hold = 0.04, wait = 0.30 },
    { type = "key", key = Enum.KeyCode.Three, hold = 0.04, wait = 0.35 },
    { type = "m1",  count = 1, gap = 0.12, wait = 0.05 },
    { type = "key", key = Enum.KeyCode.Four,  hold = 0.04, wait = 0.50 },
}

----------------------------------------------------------------
-- STATE
----------------------------------------------------------------
local armed = false
local busy = false
local token = 0
local lastRun = 0

local function characterAlive()
    local char = Players.LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    return hum ~= nil and hum.Health > 0
end

local function active(myToken)
    return armed and myToken == token and characterAlive()
end

----------------------------------------------------------------
-- INPUT HELPERS
----------------------------------------------------------------
local function tapAt(x, y)
    VIM:SendMouseButtonEvent(x, y, 0, true, game, 0)
    task.wait(0.03)
    VIM:SendMouseButtonEvent(x, y, 0, false, game, 0)
end

local function tapM1()
    if M1_POS then
        tapAt(M1_POS.X, M1_POS.Y)
    else
        local cam = workspace.CurrentCamera
        local v = cam and cam.ViewportSize or Vector2.new(800, 600)
        tapAt(v.X / 2, v.Y / 2)
    end
end

local function pressKey(keyCode, hold)
    VIM:SendKeyEvent(true, keyCode, false, game)
    task.wait(hold or 0.05)
    VIM:SendKeyEvent(false, keyCode, false, game)
end

local function runStep(step, myToken)
    if step.type == "m1" then
        for _ = 1, step.count or 1 do
            if not active(myToken) then return end
            tapM1()
            task.wait(step.gap or 0.15)
        end
    elseif step.type == "key" then
        pressKey(step.key, step.hold)
    elseif step.type == "tap" then
        if step.pos == "dash" and DASH_POS then
            tapAt(DASH_POS.X, DASH_POS.Y)
        end
    end
    task.wait(step.wait or 0)
end

----------------------------------------------------------------
-- COMBO RUNNER
----------------------------------------------------------------
local function runCombo()
    if not armed or busy then return end
    if os.clock() - lastRun < COOLDOWN then return end
    busy = true
    token += 1
    local myToken = token
    task.spawn(function()
        task.wait(START_DELAY)
        for _, step in ipairs(COMBO_AFTER_2) do
            if not active(myToken) then break end
            runStep(step, myToken)
        end
        if myToken == token then
            lastRun = os.clock()
            busy = false
        end
    end)
end

local function inRect(pos, r)
    return pos.X >= r.x and pos.X <= r.x + r.w
        and pos.Y >= r.y and pos.Y <= r.y + r.h
end

UIS.InputBegan:Connect(function(input)
    if busy or not armed then return end
    if UIS:GetFocusedTextBox() then return end
    if input.UserInputType == Enum.UserInputType.Keyboard
        and input.KeyCode == TRIGGER_KEY then
        runCombo()
    elseif input.UserInputType == Enum.UserInputType.Touch
        and SKILL2_RECT and inRect(input.Position, SKILL2_RECT) then
        runCombo()
    end
end)

----------------------------------------------------------------
-- GUI: draggable arm/disarm button (+ optional calibration label)
----------------------------------------------------------------
local old = CoreGui:FindFirstChild("TSBAutoComboGui")
if old then old:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "TSBAutoComboGui"
gui.ResetOnSpawn = false
gui.Parent = CoreGui

local button = Instance.new("TextButton")
button.Size = UDim2.fromOffset(140, 44)
button.Position = UDim2.fromOffset(20, 120)
button.Text = "AUTO: OFF"
button.TextColor3 = Color3.new(1, 1, 1)
button.Font = Enum.Font.GothamBold
button.TextSize = 16
button.BackgroundColor3 = Color3.fromRGB(160, 46, 46)
button.Parent = gui
Instance.new("UICorner", button).CornerRadius = UDim.new(0, 8)

local function setArmed(state)
    armed = state
    token += 1       -- abort any combo in progress
    busy = false
    button.Text = armed and "AUTO: ON" or "AUTO: OFF"
    button.BackgroundColor3 = armed and Color3.fromRGB(46, 160, 67) or Color3.fromRGB(160, 46, 46)
end

local label
if CALIBRATE then
    label = Instance.new("TextLabel")
    label.Size = UDim2.fromOffset(220, 30)
    label.Position = UDim2.fromOffset(20, 170)
    label.BackgroundColor3 = Color3.new(0, 0, 0)
    label.BackgroundTransparency = 0.4
    label.TextColor3 = Color3.new(1, 1, 1)
    label.Font = Enum.Font.Code
    label.TextSize = 16
    label.Text = "tap anywhere..."
    label.Parent = gui
end

local dragging, dragStart, startPos, moved = false, nil, nil, false

button.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging, moved = true, false
        dragStart, startPos = input.Position, button.Position
    end
end)

UIS.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseMovement) then
        local d = input.Position - dragStart
        if d.Magnitude > 8 then moved = true end
        button.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                                    startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)

UIS.InputEnded:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseButton1) then
        dragging = false
        if not moved then setArmed(not armed) end
    end
end)

if label then
    UIS.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch then
            label.Text = string.format("tap: %d, %d", input.Position.X, input.Position.Y)
        end
    end)
end
