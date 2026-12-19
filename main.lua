-- zero-x | Universal Visuals (Jugadores + NPCs/Bots)
-- INSERT = mostrar/ocultar menú

local UI_URL = "https://raw.githubusercontent.com/bozonuncafalla-cmyk/zerax/main/ui.lua"

local library
do
    local okGet, src = pcall(function() return game:HttpGet(UI_URL) end)
    if not okGet or type(src) ~= "string" or #src < 1000 then
        error("[zero-x] No se pudo descargar la UI: " .. tostring(src))
    end
    local i = src:find("local uis = game:GetService", 1, true)
    if i and i > 1 then src = src:sub(i) end
    local fn, err = loadstring(src)
    if not fn then error("[zero-x] La UI no compila: " .. tostring(err)) end
    local okRun, lib = pcall(fn)
    if not okRun or type(lib) ~= "table" then
        error("[zero-x] La UI no cargó: " .. tostring(lib))
    end
    library = lib
end

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer      = Players.LocalPlayer
local Camera           = workspace.CurrentCamera

local Visuals = {
    Enabled = true, Players = true, NPCs = true,
    Boxes = true, Names = true, HealthBar = true, Tracers = false,
    TeamCheck = false, MaxDistance = 1200, TextSize = 13,
    PlayerColor = Color3.fromRGB(255, 255, 255),
    NPCColor    = Color3.fromRGB(255, 128, 0),
}

local targets, connections = {}, {}

local function createDrawings()
    local box = Drawing.new("Square"); box.Thickness = 1.5; box.Filled = false
    local tracer = Drawing.new("Line"); tracer.Thickness = 1
    local nameTag = Drawing.new("Text"); nameTag.Size = Visuals.TextSize; nameTag.Center = true; nameTag.Outline = true
    local hpBar = Drawing.new("Line"); hpBar.Thickness = 2
    return { box = box, tracer = tracer, name = nameTag, hp = hpBar }
end

local function hideAll(d)
    d.box.Visible = false; d.tracer.Visible = false
    d.name.Visible = false; d.hp.Visible = false
end

local function removeTarget(model)
    local t = targets[model]
    if t then
        for _, obj in pairs(t.d) do pcall(function() obj:Remove() end) end
        targets[model] = nil
    end
end

local function addHumanoid(hum)
    local model = hum.Parent
    if not (model and model:IsA("Model")) then return end
    if model == LocalPlayer.Character or targets[model] then return end
    targets[model] = { humanoid = hum, d = createDrawings() }
end

local function getRoot(model)
    return model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
        or model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
        or model:FindFirstChild("Head")
end

for _, inst in ipairs(workspace:GetDescendants()) do
    if inst:IsA("Humanoid") then addHumanoid(inst) end
end
table.insert(connections, workspace.DescendantAdded:Connect(function(inst)
    if inst:IsA("Humanoid") then task.defer(addHumanoid, inst) end
end))
table.insert(connections, workspace.DescendantRemoving:Connect(function(inst)
    if inst:IsA("Humanoid") then removeTarget(inst.Parent) end
end))

table.insert(connections, RunService.RenderStepped:Connect(function()
    Camera = workspace.CurrentCamera
    local vp = Camera.ViewportSize
    for model, t in pairs(targets) do
        local d, hum = t.d, t.humanoid
        if not model:IsDescendantOf(workspace) then removeTarget(model) continue end

        local plr = Players:GetPlayerFromCharacter(model)
        local allowed = Visuals.Enabled and ((plr and Visuals.Players) or (not plr and Visuals.NPCs))
        local root = getRoot(model)
        if not (allowed and root and hum.Health > 0)
            or (plr and Visuals.TeamCheck and plr.Team == LocalPlayer.Team) then
            hideAll(d) continue
        end

        local dist = (root.Position - Camera.CFrame.Position).Magnitude
        if dist > Visuals.MaxDistance then hideAll(d) continue end
        local pos, onScreen = Camera:WorldToViewportPoint(root.Position)
        if not onScreen or pos.Z <= 0 then hideAll(d) continue end

        local color = plr and Visuals.PlayerColor or Visuals.NPCColor
        local scale = 1 / (pos.Z * math.tan(math.rad(Camera.FieldOfView * 0.5)) * 2) * vp.Y
        local w = math.clamp(scale * 3.5, 14, 300)
        local h = math.clamp(scale * 5.5, 22, 450)
        local x, y = pos.X - w * 0.5, pos.Y - h * 0.5

        d.box.Visible = Visuals.Boxes; d.box.Color = color
        d.box.Position = Vector2.new(x, y); d.box.Size = Vector2.new(w, h)

        d.name.Visible = Visuals.Names; d.name.Color = color; d.name.Size = Visuals.TextSize
        d.name.Text = string.format("%s [%.0fm]", plr and plr.Name or model.Name, dist)
        d.name.Position = Vector2.new(pos.X, y - 16)

        local pct = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
        d.hp.Visible = Visuals.HealthBar
        d.hp.Color = Color3.fromRGB(255 * (1 - pct), 255 * pct, 0)
        d.hp.From = Vector2.new(x - 5, y + h)
        d.hp.To = Vector2.new(x - 5, y + h - h * pct)

        d.tracer.Visible = Visuals.Tracers; d.tracer.Color = color
        d.tracer.From = Vector2.new(vp.X * 0.5, vp.Y)
        d.tracer.To = Vector2.new(pos.X, y + h)
    end
end))

local function cleanup()
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    table.clear(connections)
    for model in pairs(targets) do removeTarget(model) end
end

local original_unload = library.unload
function library:unload()
    cleanup()
    return original_unload(self)
end

local window = library:window({ name = "zero-x", size = UDim2.new(0, 500, 0, 450) })
local visualsTab  = window:tab({ name = "Visuals" })
local settingsTab = window:tab({ name = "Settings" })

local esp = visualsTab:section({ name = "ESP", side = "left" })
esp:toggle({ name = "Enabled", flag = "esp_enabled", default = Visuals.Enabled,
    callback = function(v) Visuals.Enabled = v end })

local tPlayers = esp:toggle({ name = "Players", flag = "esp_players", default = Visuals.Players,
    callback = function(v) Visuals.Players = v end })
tPlayers:colorpicker({ name = "Player Color", flag = "esp_players_color", color = Visuals.PlayerColor,
    callback = function(c) Visuals.PlayerColor = c end })

local tNPCs = esp:toggle({ name = "NPCs / Bots", flag = "esp_npcs", default = Visuals.NPCs,
    callback = function(v) Visuals.NPCs = v end })
tNPCs:colorpicker({ name = "NPC Color", flag = "esp_npcs_color", color = Visuals.NPCColor,
    callback = function(c) Visuals.NPCColor = c end })

esp:toggle({ name = "Boxes", flag = "esp_boxes", default = Visuals.Boxes,
    callback = function(v) Visuals.Boxes = v end })
esp:toggle({ name = "Names + Distance", flag = "esp_names", default = Visuals.Names,
    callback = function(v) Visuals.Names = v end })
esp:toggle({ name = "Health Bar", flag = "esp_health", default = Visuals.HealthBar,
    callback = function(v) Visuals.HealthBar = v end })
esp:toggle({ name = "Tracers", flag = "esp_tracers", default = Visuals.Tracers,
    callback = function(v) Visuals.Tracers = v end })

local filters = visualsTab:section({ name = "Filters", side = "right" })
filters:toggle({ name = "Team Check (jugadores)", flag = "esp_teamcheck", default = Visuals.TeamCheck,
    callback = function(v) Visuals.TeamCheck = v end })
filters:slider({ name = "Max Distance", flag = "esp_maxdist", min = 100, max = 5000,
    default = Visuals.MaxDistance, interval = 50, suffix = "m",
    callback = function(v) Visuals.MaxDistance = v end })
filters:slider({ name = "Text Size", flag = "esp_textsize", min = 10, max = 24,
    default = Visuals.TextSize, interval = 1,
    callback = function(v) Visuals.TextSize = v end })

local misc = settingsTab:section({ name = "Menu", side = "left" })
misc:button({ name = "Unload", callback = function() library:unload() end })

visualsTab.open_tab()

local menuOpen = true
library:connection(UserInputService.InputBegan, function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.Insert then
        menuOpen = not menuOpen
        window.set_menu_visibility(menuOpen)
    end
end)
