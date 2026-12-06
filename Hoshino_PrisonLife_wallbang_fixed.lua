local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera

local API = { Remotes = {}, State = { AutoShootRaycastInProgress = false } }

local CONFIG_DIR = "Hoshino"
local function ensureConfigDir() if not isfolder(CONFIG_DIR) then makefolder(CONFIG_DIR) end end
local function configPath(n) return CONFIG_DIR .. "/" .. n .. ".json" end

local function listConfigs()
    ensureConfigDir()
    local out = {}
    local ok, files = pcall(listfiles, CONFIG_DIR)
    if ok and files then
        for _, p in ipairs(files) do
            local n = p:match("([^/\\]+)%.json$")
            if n then out[#out + 1] = n end
        end
    end
    table.sort(out)
    return out
end

local function readConfig(n)
    local p = configPath(n)
    if not isfile(p) then return nil, "파일을 찾을 수 없음" end
    local ok, raw = pcall(readfile, p)
    if not ok then return nil, tostring(raw) end
    local ok2, obj = pcall(HttpService.JSONDecode, HttpService, raw)
    if not ok2 then return nil, "잘못된 JSON" end
    return obj
end

local function writeConfig(n, o)
    ensureConfigDir()
    return pcall(writefile, configPath(n), HttpService:JSONEncode(o))
end

local function deleteConfig(n)
    local p = configPath(n)
    if not isfile(p) then return false, "파일을 찾을 수 없음" end
    return pcall(delfile, p)
end

local LiquidGlass = loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/fischgesichtert/LiquidGlass/main/dist/LiquidGlass.lua"))()

local function notify(title, content, typ)
    LiquidGlass:Notify({ Title = title, Content = content, Type = typ or "Success" })
end

local Settings = {
    Enabled = true,
    ForceFieldCheck = true,
    TargetPart = "HumanoidRootPart",
    Method = "Raycast",
    VisibleCheck = true,
    TeamCheck = true,
    Smoothing = 0,
    HitChance = 100,
    AimSpread = 0,
    AimPrediction = 0,
    TargetGrace = 0.25,
    FOVEnabled = true,
    FOVRadius = 100,
    FOVColor = Color3.fromRGB(255, 255, 255),
    FOVThickness = 1,
    FOVModel = "Basic",
    FriendCheck = true,
    SpinbotSpeed = 0,
    ESPEnabled = false,
    ESPNamesEnabled = true,
    ESPTargetColor = Color3.fromRGB(255, 182, 255),
    TargetTeams = { Inmates = true, Guards = true, Criminals = true },
    HostileCheck = false,
    TrespassCheck = false,
    TracerColor = Color3.fromRGB(255, 182, 255),
    TracerThickness = 0.1,
    TracerESPEnabled = false,
    TracerTargetOnly = false,
    Autoshoot = false,
    WallbangEnabled = false,
    WallbangDebug = false,
    SilentAimRange = 500,
    CameraFOVEnabled = false,
    CameraFOV = 70,
    NoclipEnabled = false,
    InfiniteJumpEnabled = false,
    InvisibleEnabled = false,
    AntiInvisibleEnabled = false,
    TargetOnPlayer = {},
    IgnoreTargets = {},
    AimMode = "FOV",
    GunModEnabled = false,
    AutoFire = false,
    FastFirerateEnabled = false,
    FireRateValue = 0.01,
    AutoReloadEnabled = false,
    KillEffectEnabled = false,
    KillEffectColor = Color3.fromRGB(255, 255, 255),
    KillEffectFadeDuration = 0.25,
    KillLogsEnabled = false,
    HitLogsEnabled = false,
    HitboxExpanderEnabled = false,
    HitboxTeamCheck = true,
    GetWeaponsList = {},
    AutoGetWeapons = false,
    InfiniteStamina = false,
    HitboxSize = 1,
    HitboxTransparency = 0.5,
    HitboxShape = "Box",
    GunSwitchList = {},
    GunSwitchDelay = 0.01,
    GunSwitchEnabled = false,
    GunSwitchCycleAll = false,
    AntiSitEnabled = false,
    ESPTextColor = Color3.fromRGB(255, 255, 255),
    ESPTargetTextColor = Color3.fromRGB(255, 182, 255),
    ESPTargetNameEnabled = false,
    TargetCustomText = "대상",
    ESPNameTextSize = 12,
    ESPTargetNameTextSize = 12,
    HeadlessEnabled = false,
    KorbloxEnabled = false,
    VehicleFlyEnabled = false,
    VehicleFlyHeight = 0,
    VehicleMaxSpeedEnabled = false,
    VehicleMaxSpeed = 110,
}

task.spawn(function()
    local gunRemotes = ReplicatedStorage:WaitForChild("GunRemotes", 10)
    if not gunRemotes then return end
    API.Remotes.Shoot = gunRemotes:WaitForChild("ShootEvent", 5)
    API.Remotes.Reload = gunRemotes:WaitForChild("FuncReload", 5)
    API.Remotes.Tased = gunRemotes:WaitForChild("PlayerTased", 5)
end)

do
    local C_PRIMARY = Color3.fromRGB(255, 78, 169)
    local C_STARS   = Color3.fromRGB(213, 85, 255)
    local C_WING    = Color3.fromRGB(215, 53, 255)

    local R6_MAP = {
        UpperTorso="Torso", LowerTorso="Torso",
        LeftUpperArm="Left Arm", LeftLowerArm="Left Arm", LeftHand="Left Arm",
        RightUpperArm="Right Arm", RightLowerArm="Right Arm", RightHand="Right Arm",
        LeftUpperLeg="Left Leg", LeftLowerLeg="Left Leg", LeftFoot="Left Leg",
        RightUpperLeg="Right Leg", RightLowerLeg="Right Leg", RightFoot="Right Leg",
    }

    local function mulSeq(seq, m)
        local k = {}
        for i, kp in ipairs(seq.Keypoints) do
            k[i] = NumberSequenceKeypoint.new(kp.Time, kp.Value * m, (kp.Envelope or 0) * m)
        end
        return NumberSequence.new(k)
    end

    local AuraController = {}
    AuraController.__index = AuraController

    function AuraController.new(char, origColor, buildFn)
        local self = setmetatable({}, AuraController)
        self.character, self.originalColor = char, origColor
        self.topLevel, self.parts = {}, {}
        self.rainbowHue, self.gradientPhase = 0, 0
        self.state = {
            enabled=true, size=1, speed=1, glow=1,
            colorMode="Original Color", primary=origColor, secondary=origColor, transition=1,
        }
        buildFn(self)
        return self
    end

    function AuraController:track(obj) table.insert(self.topLevel, obj); return obj end

    function AuraController:register(obj, baseColor)
        table.insert(self.parts, {
            obj=obj, baseColor=baseColor,
            baseSize=obj:IsA("ParticleEmitter") and obj.Size or nil,
            baseRate=obj:IsA("ParticleEmitter") and obj.Rate or nil,
            baseRotSpeed=obj:IsA("ParticleEmitter") and obj.RotSpeed or nil,
            baseBrightness=obj.Brightness or 0,
            baseWidth0=obj:IsA("Beam") and obj.Width0 or nil,
            baseWidth1=obj:IsA("Beam") and obj.Width1 or nil,
            baseTextureSpeed=obj:IsA("Beam") and obj.TextureSpeed or nil,
        })
        return obj
    end

    function AuraController:destroy()
        for _, o in ipairs(self.topLevel) do if o and o.Parent then o:Destroy() end end
        self.topLevel, self.parts = {}, {}
    end

    function AuraController:applyOriginalColors()
        for _, p in ipairs(self.parts) do p.obj.Color = p.baseColor end
    end

    function AuraController:applyColor(c1, c2)
        local seq = (c2 and c1 ~= c2)
            and ColorSequence.new({ColorSequenceKeypoint.new(0, c1), ColorSequenceKeypoint.new(1, c2)})
            or ColorSequence.new(c1)
        for _, p in ipairs(self.parts) do p.obj.Color = seq end
    end

    function AuraController:applySize(s)
        for _, p in ipairs(self.parts) do
            if p.obj:IsA("ParticleEmitter") then
                p.obj.Size = mulSeq(p.baseSize, s)
            else
                p.obj.Width0 = p.baseWidth0 * s
                p.obj.Width1 = p.baseWidth1 * s
            end
        end
    end

    function AuraController:applySpeed(m)
        for _, p in ipairs(self.parts) do
            if p.obj:IsA("ParticleEmitter") then
                p.obj.Rate = p.baseRate * m
                p.obj.RotSpeed = NumberRange.new(p.baseRotSpeed.Min * m, p.baseRotSpeed.Max * m)
            else
                p.obj.TextureSpeed = p.baseTextureSpeed * m
            end
        end
    end

    function AuraController:applyGlow(m)
        for _, p in ipairs(self.parts) do p.obj.Brightness = p.baseBrightness * m end
    end

    function AuraController:applyEnabled(b)
        for _, p in ipairs(self.parts) do p.obj.Enabled = b end
    end

    function AuraController:setColorMode(mode)
        self.state.colorMode = mode
        if mode == "Original Color" then self:applyOriginalColors()
        elseif mode == "Custom Color" then self:applyColor(self.state.primary)
        elseif mode == "Gradient" then self:applyColor(self.state.primary, self.state.secondary)
        end
    end

    function AuraController:setColors(c1, c2)
        self.state.primary = c1
        if c2 then self.state.secondary = c2 end
        if self.state.colorMode == "Custom Color" then self:applyColor(c1)
        elseif self.state.colorMode == "Gradient" then self:applyColor(c1, self.state.secondary) end
    end

    function AuraController:tick(dt)
        if not self.state.enabled then return end
        if self.state.colorMode == "Rainbow" then
            self.rainbowHue = (self.rainbowHue + dt * self.state.transition * 0.2) % 1
            self:applyColor(Color3.fromHSV(self.rainbowHue, 1, 1))
        elseif self.state.colorMode == "Gradient" then
            self.gradientPhase = (self.gradientPhase + dt * self.state.transition * 0.15) % 1
            local ph = math.sin(self.gradientPhase * math.pi * 2) * 0.5 + 0.5
            local pr, sr = self.state.primary, self.state.secondary
            local mid = Color3.new(
                pr.R*(1-ph) + sr.R*ph,
                pr.G*(1-ph) + sr.G*ph,
                pr.B*(1-ph) + sr.B*ph)
            local seq = ColorSequence.new({
                ColorSequenceKeypoint.new(0, pr),
                ColorSequenceKeypoint.new(0.5, mid),
                ColorSequenceKeypoint.new(1, sr),
            })
            for _, p in ipairs(self.parts) do p.obj.Color = seq end
        end
    end

    local PARTICLE_DEFAULTS = {
        Lifetime = NumberRange.new(1, 1),
        Speed = NumberRange.new(0, 0),
        Rotation = NumberRange.new(0, 360),
        RotSpeed = NumberRange.new(0, 0),
        SpreadAngle = Vector2.new(5, 5),
        LightEmission = 1,
        LightInfluence = 0,
        Brightness = 2,
        ZOffset = 0,
        LockedToPart = true,
        EmissionDirection = Enum.NormalId.Top,
        Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
        Shape = Enum.ParticleEmitterShape.Box,
        ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward,
        ShapePartial = 1,
        ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
        Enabled = true,
    }

    local OUTLINE_SIZE = NumberSequence.new({
        NumberSequenceKeypoint.new(0,   0,    0),
        NumberSequenceKeypoint.new(0.2, 0.3,  0),
        NumberSequenceKeypoint.new(0.5, 0.25, 0),
        NumberSequenceKeypoint.new(0.8, 0.15, 0),
        NumberSequenceKeypoint.new(1,   0,    0),
    })
    local OUTLINE_TRANS = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0, 0),
        NumberSequenceKeypoint.new(1, 0, 0),
    })

    local function buildAuraModel1(ctrl)
        local char = ctrl.character
        local function getPart(name)
            local p = char:FindFirstChild(name)
            if p then return p end
            local r6 = R6_MAP[name]
            if r6 then p = char:FindFirstChild(r6) end
            return p or char:FindFirstChild("HumanoidRootPart")
        end

        local function attach(parent, name, cf)
            local a = Instance.new("Attachment")
            a.Name, a.CFrame, a.Parent = name, cf, parent
            ctrl:track(a)
            return a
        end

        local function makeParticle(parent, cfg, trackTop)
            local p = Instance.new("ParticleEmitter")
            for k, v in pairs(PARTICLE_DEFAULTS) do p[k] = v end
            p.Name, p.Texture = cfg.name or "Particle", cfg.texture
            p.Color        = ColorSequence.new(cfg.color)
            p.Size         = cfg.size
            p.Transparency = cfg.transparency
            p.Rate         = cfg.rate
            if cfg.lifetime          then p.Lifetime          = cfg.lifetime          end
            if cfg.speed             then p.Speed             = cfg.speed             end
            if cfg.rotation          then p.Rotation          = cfg.rotation          end
            if cfg.rotSpeed          then p.RotSpeed          = cfg.rotSpeed          end
            if cfg.spreadAngle       then p.SpreadAngle       = cfg.spreadAngle       end
            if cfg.zOffset           then p.ZOffset           = cfg.zOffset           end
            if cfg.emissionDirection then p.EmissionDirection = cfg.emissionDirection end
            if cfg.orientation       then p.Orientation       = cfg.orientation       end
            if cfg.shape             then p.Shape             = cfg.shape             end
            if cfg.squash then pcall(function() p.Squash = cfg.squash end) end
            if cfg.flipbook then
                pcall(function()
                    p.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
                    p.FlipbookFramerate = NumberRange.new(1, 1)
                    p.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
                    p.FlipbookStartRandom = false
                end)
            end
            p.Parent = parent
            if trackTop then ctrl:track(p) end
            ctrl:register(p, p.Color)
            return p
        end

        local function makeBeam(a0, a1, baseColor)
            local b = Instance.new("Beam")
            b.Texture = "http://www.roblox.com/asset/?id=5059527230"
            b.Color = ColorSequence.new(baseColor)
            b.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1, 0),
                NumberSequenceKeypoint.new(0.5, 0.9, 0),
                NumberSequenceKeypoint.new(1, 1, 0),
            })
            b.Width0, b.Width1 = 2, 2
            b.TextureSpeed, b.TextureLength = 1, 0.1
            b.TextureMode = Enum.TextureMode.Stretch
            b.LightEmission, b.LightInfluence = 1, 0
            b.Brightness, b.Segments, b.ZOffset, b.Enabled = 10, 10, 0.1, true
            b.Attachment0, b.Attachment1, b.Parent = a0, a1, a0
            ctrl:register(b, b.Color)
            return b
        end

        local function makeOutline(parent, rate, shape, trackTop)
            return makeParticle(parent, {
                name="Outline", texture="rbxassetid://5561954395", color=C_PRIMARY,
                size=OUTLINE_SIZE, transparency=OUTLINE_TRANS, rate=rate,
                rotSpeed=NumberRange.new(-30, 30), spreadAngle=Vector2.new(0, 0),
                zOffset=-0.5, orientation=Enum.ParticleOrientation.FacingCamera,
                shape=shape or Enum.ParticleEmitterShape.Box,
            }, trackTop)
        end

        local head = getPart("Head")
        local halo = attach(head, "Halo", CFrame.new(
            -0.25, 0.933013, 0.25882,
            0.965932, -0.249973, 0.0670034,
            0.258797, 0.933026, -0.249973,
            -2.93739e-05, 0.258797, 0.965932))
        for _, r in ipairs({{"Ring1", 2.5, 3}, {"Ring2", 2.0, 3}}) do
            makeParticle(halo, {
                name=r[1], texture="rbxassetid://8819682608", color=C_PRIMARY,
                size=NumberSequence.new({
                    NumberSequenceKeypoint.new(0, r[2], 0),
                    NumberSequenceKeypoint.new(1, r[3], 0),
                }),
                transparency=NumberSequence.new({
                    NumberSequenceKeypoint.new(0,   1, 0),
                    NumberSequenceKeypoint.new(0.2, 0, 0),
                    NumberSequenceKeypoint.new(0.8, 0, 0),
                    NumberSequenceKeypoint.new(1,   1, 0),
                }),
                rate=7, speed=NumberRange.new(0.001, 0.001),
                rotSpeed=NumberRange.new(-400, 400),
            })
        end
        makeOutline(head, 20, Enum.ParticleEmitterShape.Sphere, true)

        local hrp   = getPart("HumanoidRootPart")
        local floor = attach(hrp, "Floor", CFrame.new(0, -3, 0))
        local floorSize = NumberSequence.new({
            NumberSequenceKeypoint.new(0,   0,   0),
            NumberSequenceKeypoint.new(0.3, 1,   0),
            NumberSequenceKeypoint.new(0.6, 2.5, 0),
            NumberSequenceKeypoint.new(0.8, 4,   0),
            NumberSequenceKeypoint.new(1,   6,   0),
        })
        local squash1 = NumberSequence.new({NumberSequenceKeypoint.new(0, 0, 0), NumberSequenceKeypoint.new(1, 0, 0.2)})

        makeParticle(floor, {
            name="Ambient1", texture="rbxassetid://7216855136", color=C_PRIMARY,
            size=NumberSequence.new({
                NumberSequenceKeypoint.new(0,   0, 0),
                NumberSequenceKeypoint.new(0.3, 2, 0),
                NumberSequenceKeypoint.new(0.6, 5, 0),
                NumberSequenceKeypoint.new(0.8, 8, 0),
                NumberSequenceKeypoint.new(1,  12, 0),
            }),
            transparency=NumberSequence.new({
                NumberSequenceKeypoint.new(0,   1,   0),
                NumberSequenceKeypoint.new(0.2, 0.3, 0),
                NumberSequenceKeypoint.new(1,   1,   0),
            }),
            lifetime=NumberRange.new(2, 2), rate=20,
            speed=NumberRange.new(0.001, 0.001), rotSpeed=NumberRange.new(-40, 40),
            spreadAngle=Vector2.new(0.001, 0.001), squash=squash1,
        })
        makeParticle(floor, {
            name="Ambient2", texture="https://assetgame.roblox.com/asset/?id=12713358087&assetName=crescent",
            color=C_PRIMARY, size=floorSize,
            transparency=NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0, 0),
                NumberSequenceKeypoint.new(1, 1, 0),
            }),
            lifetime=NumberRange.new(2, 2), rate=20,
            speed=NumberRange.new(0.001, 0.001), rotSpeed=NumberRange.new(-600, 600),
            spreadAngle=Vector2.new(0.001, 0.001), squash=squash1,
        })
        makeParticle(floor, {
            name="Stars", texture="rbxassetid://7216849325", color=C_STARS, size=floorSize,
            transparency=NumberSequence.new({
                NumberSequenceKeypoint.new(0,   0,   0),
                NumberSequenceKeypoint.new(0.6, 0.2, 0),
                NumberSequenceKeypoint.new(1,   1,   0),
            }),
            lifetime=NumberRange.new(2, 2), rate=20,
            speed=NumberRange.new(0.001, 0.001), rotSpeed=NumberRange.new(-30, 30),
            spreadAngle=Vector2.new(0.001, 0.001),
            squash=NumberSequence.new({NumberSequenceKeypoint.new(0, 0, 0), NumberSequenceKeypoint.new(1, 2, 0)}),
        })

        local BEAM_CFG = {
            {"Beam4", CFrame.new( 0,   -1,  0.5,  0, 1, 0, 0, 0, 1,  1, 0, 0)},
            {"Beam1", CFrame.new( 0.5, -1,  0,    1, 0, -0, 0, 0, 1, 0, -1, 0)},
            {"Beam2", CFrame.new(-0.5, -1,  0,   -1, 0, 0, 0, 0, 1, 0,  1, -0)},
            {"Beam3", CFrame.new( 0,   -1, -0.5,  0, -1, 0, 0, 0, 1, -1, 0, 0)},
        }
        local function buildArm(part)
            for _, b in ipairs(BEAM_CFG) do
                local a0 = attach(part, b[1], b[2])
                local a1 = Instance.new("Attachment")
                a1.Name, a1.CFrame, a1.Parent = "Attachment", CFrame.new(0, 0, 2), a0
                makeBeam(a0, a1, C_PRIMARY)
            end
            makeOutline(part, 20, nil, true)
        end
        buildArm(getPart("LeftUpperArm"))
        buildArm(getPart("RightUpperArm"))

        makeOutline(getPart("LeftUpperLeg"),  20, nil, true)
        makeOutline(getPart("RightUpperLeg"), 20, nil, true)

        local torso  = getPart("UpperTorso")
        local center = attach(torso, "Center", CFrame.new(0, 0, 0))
        makeParticle(center, {
            name="Ambient", texture="rbxassetid://11402221943", color=C_PRIMARY,
            size=NumberSequence.new({
                NumberSequenceKeypoint.new(0, 3, 0),
                NumberSequenceKeypoint.new(1, 4, 0),
            }),
            transparency=NumberSequence.new({
                NumberSequenceKeypoint.new(0,   1,   0),
                NumberSequenceKeypoint.new(0.5, 0.3, 0),
                NumberSequenceKeypoint.new(1,   1,   0),
            }),
            lifetime=NumberRange.new(2, 2), rate=5,
            speed=NumberRange.new(0.5, 0.5), rotSpeed=NumberRange.new(0, 0),
            spreadAngle=Vector2.new(180, 180),
            orientation=Enum.ParticleOrientation.FacingCamera,
            flipbook=true,
        })
        makeOutline(torso, 35, nil, true)

        local function buildWing(name, cf, dir)
            local w = attach(torso, name, cf)
            makeParticle(w, {
                name="Wing", texture="http://www.roblox.com/asset/?id=13267054240", color=C_WING,
                size=NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 2.75, 0),
                    NumberSequenceKeypoint.new(1, 3.5,  0),
                }),
                transparency=NumberSequence.new({
                    NumberSequenceKeypoint.new(0,   0.944444, 0),
                    NumberSequenceKeypoint.new(0.2, 0,        0),
                    NumberSequenceKeypoint.new(0.8, 0,        0),
                    NumberSequenceKeypoint.new(1,   1,        0),
                }),
                rate=4, speed=NumberRange.new(0.05, 0.05),
                rotation=NumberRange.new(-15, -15), rotSpeed=NumberRange.new(0, 0),
                spreadAngle=Vector2.new(0, 0), zOffset=0,
                emissionDirection=dir,
                orientation=Enum.ParticleOrientation.VelocityPerpendicular,
            })
        end
        buildWing("RightWing", CFrame.new( 2, 0.5, 1,  0.96593, 0, -0.258805, 0, 1, 0,  0.258805, 0, 0.96593), Enum.NormalId.Front)
        buildWing("LeftWing",  CFrame.new(-2, 0.5, 1,  0.96593, 0,  0.258805, 0, 1, -0, -0.258805, 0, 0.96593), Enum.NormalId.Back)
    end

    local function ns(points)
        local k = {}
        for i = 1, #points, 2 do
            k[#k + 1] = NumberSequenceKeypoint.new(points[i], points[i + 1])
        end
        return NumberSequence.new(k)
    end

    local A2_COLOR = {
        a    = Color3.new(1, 0.705882, 0.415686),
        b    = Color3.new(1, 0.768627, 0.564706),
        c    = Color3.new(1, 0.690196, 0.439216),
        d    = Color3.new(1, 0.901961, 0.545098),
        wing = Color3.new(0.231373, 0.223529, 0.129412),
        beam = Color3.new(0.290196, 0.266667, 0.137255),
    }

    local A2_SEQ = {
        zero      = ns({0, 0, 1, 0}),
        sq2       = ns({0, 2, 1, 2}),
        sqHalf    = ns({0, 0.5, 1, 0.5}),
        sqRamp    = ns({0, 0, 0.1, 0.02, 0.2, 0.04, 0.3, 0.06, 0.4, 0.08, 0.5, 0.1, 0.6, 0.12, 0.7, 0.14, 0.8, 0.16, 0.9, 0.18, 1, 0.2}),
        sqFlame   = ns({0, 0, 0.1, 0.1, 0.2, 0.2, 0.3, 0.3, 0.4, 0.4, 0.5, 0.5, 0.6, 0.6, 0.7, 0.7, 0.8, 0.8, 0.9, 0.9, 1, 1}),
        fadeBlast = ns({0, 1, 0.505038, 0.89375, 1, 1}),
        fadeRing  = ns({0, 1, 0.5, 0.53125, 1, 1}),
        fadeWind  = ns({0, 1, 0.501259, 0.89375, 1, 1}),
        fadeStar  = ns({0, 1, 0.502519, 0, 1, 1}),
        fadeBody  = ns({0, 1, 0.501259, 0, 1, 1}),
        fadeFlame = ns({0, 1, 0.198992, 0, 1, 1}),
        fadeWing  = ns({0, 0.944444, 0.2, 0, 0.8, 0, 1, 1}),
        fadeTwo   = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1, 0),
            NumberSequenceKeypoint.new(0.0846154, 0.7375, 0.083156),
            NumberSequenceKeypoint.new(1, 1, 0),
        }),
        sizeStar   = ns({0, 7.22697, 0.1, 6.50427, 0.2, 5.78157, 0.3, 5.05888, 0.4, 4.33618, 0.5, 3.61348, 0.6, 2.89079, 0.7, 2.16809, 0.8, 1.44539, 0.9, 0.722697, 1, 0}),
        sizeBlast  = ns({0, 0, 0.1, 2.02947, 0.2, 4.05893, 0.3, 6.0884, 0.4, 8.11786, 0.5, 10.1473, 0.6, 12.1768, 0.7, 14.2063, 0.8, 16.2357, 0.9, 18.2652, 1, 20.2947}),
        sizeRing   = ns({0, 0, 0.1, 1.60944, 0.2, 3.12836, 0.3, 4.54628, 0.4, 5.85037, 0.5, 7.02454, 0.6, 8.04827, 0.7, 8.89471, 0.8, 9.52834, 0.9, 9.90427, 1, 10}),
        sizeErica  = ns({0, 0, 0.1, 2.40852, 0.2, 4.81704, 0.3, 7.22556, 0.4, 9.63409, 0.5, 12.0426, 0.6, 14.4511, 0.7, 16.8596, 0.8, 19.2682, 0.9, 21.6767, 1, 24.0852}),
        sizeWind   = ns({0, 0, 0.1, 1.8857, 0.2, 3.66533, 0.3, 5.32664, 0.4, 6.85457, 0.5, 8.23029, 0.6, 9.42974, 0.7, 10.4215, 0.8, 11.1639, 0.9, 11.6043, 1, 11.7165}),
        sizeDebris = ns({0, 0, 0.1, 1.62377, 0.2, 3.15621, 0.3, 4.58676, 0.4, 5.90245, 0.5, 7.08708, 0.6, 8.11992, 0.7, 8.9739, 0.8, 9.61316, 0.9, 9.99244, 1, 10.089}),
        sizeSmack  = ns({0, 0, 0.1, 2.93426, 0.2, 5.86852, 0.3, 8.80278, 0.4, 11.737, 0.5, 14.6713, 0.6, 17.6056, 0.7, 20.5398, 0.8, 23.4741, 0.9, 26.4083, 1, 29.3426}),
        sizeSpec   = ns({0, 0.775798, 0.1, 0.698218, 0.2, 0.620638, 0.3, 0.543059, 0.4, 0.465479, 0.5, 0.387899, 0.6, 0.310319, 0.7, 0.232739, 0.8, 0.15516, 0.9, 0.0775798, 1, 0}),
        sizeSmoke  = ns({0, 0, 0.1, 0.377261, 0.2, 0.733302, 0.3, 1.06567, 0.4, 1.37136, 0.5, 1.64659, 0.6, 1.88655, 0.7, 2.08496, 0.8, 2.23349, 0.9, 2.32161, 1, 2.34405}),
        sizeFlat   = ns({0, 2.81286, 1, 2.81286}),
        sizeFlame  = ns({0, 1.41871, 1, 1.41871}),
        sizeWing   = ns({0, 2.75, 1, 3}),
        sizeTwo    = ns({0, 3.4375, 0.0885287, 3.9375, 1, 4.9375}),
    }

    local ORIENT_PARALLEL = Enum.ParticleOrientation.VelocityParallel
    local ORIENT_CAMERA   = Enum.ParticleOrientation.FacingCamera

    local A2_ROOT = {
        {"Wavy Glowing Star Shine8x8", {tex="139843022964858", tint=A2_COLOR.a, size=A2_SEQ.sizeStar, trans=A2_SEQ.fadeStar, life={0.1, 0.5}, rate=15, speed={0.00443026, 0.00443026}, rot={50, 50}, rotSpeed={0, 0}, spread={0, 0}, emission=0, bright=5, squash=A2_SEQ.sq2, time=0.2, flip="Grid8x8"}},
        {"Transparenct Blast 1", {tex="15846370432", tint=A2_COLOR.a, size=A2_SEQ.sizeBlast, trans=A2_SEQ.fadeBlast, life={1, 1}, rate=12, speed={0.0138699, 0.0138699}, rot={-360, 360}, rotSpeed={25, 25}, spread={-5, 5}, emission=1, bright=12, time=1}},
        {"Peculiar overlay", {tex="117427578305415", tint=A2_COLOR.a, size=A2_SEQ.sizeRing, trans=A2_SEQ.fadeRing, life={1, 1}, rate=2, speed={0.0145826, 0.0145826}, rot={0, 0}, rotSpeed={0, 0}, spread={-5, 5}, emission=0, bright=12, time=0.5, flip="Grid4x4"}},
        {"Erica Water Wave Blur 8x8", {tex="123266658426840", tint=A2_COLOR.a, size=A2_SEQ.sizeErica, trans=A2_SEQ.fadeBlast, life={1, 1}, rate=12, speed={0.0164605, 0.0164605}, rot={-360, 360}, rotSpeed={25, 25}, spread={-5, 5}, emission=1, bright=5, time=0.2, flip="Grid8x8"}},
        {"Wavy Glowing Star Shine8x8", {tex="139843022964858", tint=A2_COLOR.a, size=A2_SEQ.sizeStar, trans=A2_SEQ.fadeStar, life={0.1, 0.5}, rate=15, speed={0.00443026, 0.00443026}, rot={-50, -50}, rotSpeed={0, 0}, spread={0, 0}, emission=0, bright=5, squash=A2_SEQ.sq2, time=0.2, flip="Grid8x8"}},
        {"Circle2", {tex="16877839414", tint=A2_COLOR.a, size=A2_SEQ.sizeBlast, trans=A2_SEQ.fadeBlast, life={1, 1}, rate=12, speed={0.0138699, 0.0138699}, rot={-360, 360}, rotSpeed={25, 25}, spread={-5, 5}, emission=1, bright=12, time=0.5, flip="Grid4x4"}},
        {"Faint Flash Step 8x8", {tex="85206115924515", tint=A2_COLOR.a, size=A2_SEQ.sizeErica, trans=A2_SEQ.fadeBlast, life={1, 1}, rate=12, speed={0.0164605, 0.0164605}, rot={-5, 5}, rotSpeed={0, 0}, spread={-5, 5}, emission=1, bright=12, orient=Enum.ParticleOrientation.FacingCameraWorldUp, squash=A2_SEQ.sqHalf, time=0.2, flip="Grid8x8"}},
        {"Rotating Wind Circle", {tex="18281460865", tint=A2_COLOR.a, size=A2_SEQ.sizeRing, trans=A2_SEQ.fadeRing, life={1, 1}, rate=3, speed={0.0145826, 0.0145826}, rot={-360, 360}, rotSpeed={0, 0}, spread={-5, 5}, emission=0, bright=12, time=0.5, flip="Grid4x4"}},
        {"WindOne", {tex="14621031119", tint=A2_COLOR.a, size=A2_SEQ.sizeWind, trans=A2_SEQ.fadeWind, life={1, 1}, rate=5, speed={0.0170857, 0.0170857}, rot={-360, 360}, rotSpeed={-250, 250}, spread={-12, 12}, emission=0, bright=5, time=0.5, flip="Grid4x4"}},
        {"New149", {tex="13367229656", tint=A2_COLOR.a, size=A2_SEQ.sizeWind, trans=A2_SEQ.fadeWind, life={1, 1}, rate=12, speed={0.0170857, 0.0170857}, rot={-360, 360}, rotSpeed={-500, 500}, spread={-25, 25}, emission=1, bright=5, time=0.3}},
        {"glowing debris spec", {tex="112386621322440", tint=A2_COLOR.a, size=A2_SEQ.sizeDebris, trans=A2_SEQ.fadeStar, life={1, 1}, rate=6, speed={0.0147124, 0.0147124}, rot={0, 0}, rotSpeed={0, 0}, spread={-5, 5}, emission=0, bright=45, time=0.5, flip="Grid4x4"}},
        {"Circular Smack", {tex="18140248952", tint=A2_COLOR.a, size=A2_SEQ.sizeSmack, trans=A2_SEQ.fadeBlast, life={1, 1}, rate=12, speed={0.0200535, 0.0200535}, rot={-360, 360}, rotSpeed={25, 25}, spread={-5, 5}, emission=1, bright=12, time=0.2, flip="Grid4x4"}},
    }

    local A2_BODY_PARTS = {"UpperTorso", "LeftUpperLeg", "Head", "RightUpperArm", "RightUpperLeg", "LeftUpperArm"}

    local A2_BODY = {
        {"OffCentered Spec 37", {tex="15394194008", tint=A2_COLOR.b, size=A2_SEQ.sizeSpec, trans=A2_SEQ.fadeBody, life={0.4, 1.2}, rate=12, speed={4.12512, 8.25025}, rot={-360, 360}, rotSpeed={-250, 250}, spread={-360, 360}, emission=0, bright=12, z=-2, orient=ORIENT_PARALLEL, drag=5, accel=Vector3.new(0, 10.2028, 0), time=0.6}},
        {"Faint Flash Step 8x8", {tex="85206115924515", tint=A2_COLOR.b, size=A2_SEQ.sizeFlat, trans=A2_SEQ.fadeBody, life={0.1, 0.1}, rate=5, speed={0.00046881, 0.00046881}, rot={0, 0}, rotSpeed={0, 0}, spread={0, 0}, emission=0, bright=15, orient=ORIENT_CAMERA, squash=A2_SEQ.sqRamp, time=0.5, flip="Grid8x8"}},
        {"Purple Lightning", {tex="13013256540", tint=A2_COLOR.b, size=A2_SEQ.sizeFlat, trans=A2_SEQ.fadeBody, life={0.1, 0.1}, rate=15, speed={0.00046881, 0.00046881}, rot={-360, 360}, rotSpeed={0, 0}, spread={-360, 360}, emission=0, bright=1, orient=ORIENT_PARALLEL, time=0.15, flip="Grid4x4"}},
        {"Firm Smoke", {tex="14727016281", tint=A2_COLOR.c, size=A2_SEQ.sizeSmoke, trans=A2_SEQ.fadeBody, life={0.4, 0.7}, rate=25, speed={0.00241184, 0.00241184}, rot={-360, 360}, rotSpeed={0, 0}, spread={0, 0}, emission=0, bright=15, orient=ORIENT_CAMERA, squash=A2_SEQ.sqRamp, time=0.15, flip="Grid8x8"}},
        {"Cut Smoke", {tex="11799607237", tint=A2_COLOR.b, size=A2_SEQ.sizeSmoke, trans=A2_SEQ.fadeBody, life={1, 1}, rate=12, speed={0.00241184, 0.00241184}, rot={-15, 15}, rotSpeed={0, 0}, spread={0, 0}, emission=0, bright=15, orient=ORIENT_CAMERA, squash=A2_SEQ.sqRamp, time=0.5, flip="Grid8x8"}},
        {"Realistic flame dissolve", {tex="135579750139927", tint=A2_COLOR.b, size=A2_SEQ.sizeFlame, trans=A2_SEQ.fadeFlame, life={0.4, 1.2}, rate=2, speed={8.51224, 17.0245}, rot={90, 90}, rotSpeed={-5, 5}, spread={-360, 360}, emission=0, bright=3, z=-4, locked=false, orient=ORIENT_PARALLEL, drag=12, accel=Vector3.new(0, 22.3445, 0), squash=A2_SEQ.sqFlame, time=0.8, flip="Grid4x4"}},
    }

    local A2_WING = {tex="13326678344", tint=A2_COLOR.wing, size=A2_SEQ.sizeWing, trans=A2_SEQ.fadeWing, life={1, 1}, rate=5, speed={0.05, 0.05}, rot={-15, -15}, rotSpeed={0, 0}, spread={0, 0}, emission=1, bright=0.46, dir=Enum.NormalId.Front, time=1}

    local A2_TWO = {tex="8904012224", tint=A2_COLOR.d, size=A2_SEQ.sizeTwo, trans=A2_SEQ.fadeTwo, life={1, 2}, rate=13, speed={0.1, 0.1}, rot={-180, -180}, rotSpeed={-100, 100}, spread={8, 8}, emission=1, influence=0.15, bright=5, time=0.9}

    local A2_HEAD_CF_A = CFrame.new(-0.410828, 0.928989, 3.78369, 0.989699, -0.12969, -0.0606259, 0.12969, 0.991547, -0.00395166, 0.0606258, -0.00395163, 0.998153)
    local A2_HEAD_CF_B = CFrame.new(-0.252136, 2.84339, -2.90198, 0.989699, -0.143161, 1.11759e-08, 0.12969, 0.896574, -0.42348, 0.0606258, 0.419118, 0.905905)
    local A2_HEAD_CF_C = CFrame.new(-0.329773, 1.87999, 0.426636, 0.989699, -0.141391, -0.0224414, 0.12969, 0.951873, -0.277701, 0.0606258, 0.27193, 0.960405)
    local A2_WING_CF_L = CFrame.new(-2.67218, 0.5, 1.43991, -0.96593, 0, -0.258805, 0, 1, 0, 0.258805, 0, -0.96593)
    local A2_WING_CF_R = CFrame.new(2.74165, 0.5, 1.53741, 0.96593, 0, -0.258805, 0, 1, 0, 0.258805, 0, 0.96593)

    local function createA2Emitter(parent, name, c)
        local p = Instance.new("ParticleEmitter")
        p.Name = name
        local function set(prop, value)
            pcall(function() p[prop] = value end)
        end
        set("Texture", "rbxassetid://" .. c.tex)
        set("Color", ColorSequence.new(c.tint))
        set("Size", c.size)
        set("Transparency", c.trans)
        set("Lifetime", NumberRange.new(c.life[1], c.life[2]))
        set("Rate", c.rate)
        set("Speed", NumberRange.new(c.speed[1], c.speed[2]))
        set("Rotation", NumberRange.new(c.rot[1], c.rot[2]))
        set("RotSpeed", NumberRange.new(c.rotSpeed[1], c.rotSpeed[2]))
        set("SpreadAngle", Vector2.new(c.spread[1], c.spread[2]))
        set("LightEmission", c.emission)
        set("LightInfluence", c.influence or 0)
        set("Brightness", c.bright)
        set("ZOffset", c.z or 0)
        set("LockedToPart", c.locked ~= false)
        set("EmissionDirection", c.dir or Enum.NormalId.Top)
        set("Orientation", c.orient or Enum.ParticleOrientation.VelocityPerpendicular)
        set("Drag", c.drag or 0)
        set("Acceleration", c.accel or Vector3.new(0, 0, 0))
        set("Squash", c.squash or A2_SEQ.zero)
        set("TimeScale", c.time)
        set("VelocityInheritance", 0)
        set("Shape", Enum.ParticleEmitterShape.Box)
        set("ShapeInOut", Enum.ParticleEmitterShapeInOut.Outward)
        set("ShapePartial", 1)
        set("ShapeStyle", Enum.ParticleEmitterShapeStyle.Volume)
        set("FlipbookLayout", Enum.ParticleFlipbookLayout[c.flip or "None"])
        if c.flip then
            set("FlipbookFramerate", NumberRange.new(1, 1))
            set("FlipbookMode", Enum.ParticleFlipbookMode.OneShot)
            set("FlipbookStartRandom", false)
        end
        set("Enabled", true)
        p.Parent = parent
        return p
    end

    local function buildAuraModel2(ctrl)
        local char = ctrl.character
        local function getPart(name)
            local p = char:FindFirstChild(name)
            if p then return p end
            local r6 = R6_MAP[name]
            if r6 then p = char:FindFirstChild(r6) end
            return p or char:FindFirstChild("HumanoidRootPart")
        end

        local function attach(parent, name, cf)
            local a = Instance.new("Attachment")
            a.Name, a.CFrame, a.Parent = name, cf, parent
            ctrl:track(a)
            return a
        end

        local function put(parent, name, cfg, trackTop)
            local p = createA2Emitter(parent, name, cfg)
            if trackTop then ctrl:track(p) end
            ctrl:register(p, p.Color)
            return p
        end

        local function beam(parent, a0, a1, tex, transparency, curve0, curve1, emission)
            local b = Instance.new("Beam")
            local function set(prop, value)
                pcall(function() b[prop] = value end)
            end
            set("Name", "Beam")
            set("Texture", tex)
            set("Color", ColorSequence.new(A2_COLOR.beam))
            set("Transparency", ns({0, transparency, 1, transparency}))
            set("Width0", 1)
            set("Width1", 1)
            set("CurveSize0", curve0)
            set("CurveSize1", curve1)
            set("TextureSpeed", 1)
            set("TextureLength", 1)
            set("TextureMode", Enum.TextureMode.Stretch)
            set("LightEmission", emission)
            set("LightInfluence", 1)
            set("Brightness", 1)
            set("FaceCamera", false)
            set("Segments", 10)
            set("ZOffset", 0)
            set("Enabled", true)
            b.Attachment0, b.Attachment1 = a0, a1
            b.Parent = parent
            ctrl:register(b, b.Color)
            return b
        end

        local rootAttach = attach(getPart("HumanoidRootPart"), "Attachment", CFrame.new(0, -2.70016, 0))
        for _, e in ipairs(A2_ROOT) do
            put(rootAttach, e[1], e[2], false)
        end

        for _, partName in ipairs(A2_BODY_PARTS) do
            local part = getPart(partName)
            for _, e in ipairs(A2_BODY) do
                put(part, e[1], e[2], true)
            end
        end

        local torso = getPart("UpperTorso")
        put(attach(torso, "LeftWing", A2_WING_CF_L), "Wing", A2_WING, false)
        put(attach(torso, "RightWing", A2_WING_CF_R), "Wing", A2_WING, false)

        local head = getPart("Head")
        local ha1 = attach(head, "Attachment2", A2_HEAD_CF_A)
        local ha2 = attach(head, "Attachment2", A2_HEAD_CF_A)
        local hb1 = attach(head, "Attachment1", A2_HEAD_CF_B)
        local hb2 = attach(head, "Attachment1", A2_HEAD_CF_B)
        local hc  = attach(head, "Attachment", A2_HEAD_CF_C)

        local TEX_A = "http://www.roblox.com/asset/?id=5309396094"
        local TEX_B = "rbxassetid://5830549480"
        beam(ha1, ha2, hb2, TEX_A, 0.3, -5, 5, 1)
        beam(ha2, hb1, ha2, TEX_B, 0.5, -5, 5, 0)
        beam(hb1, ha2, hb1, TEX_B, 0.5, 5, -5, 0)
        beam(hb2, hb2, ha1, TEX_A, 0.3, 5, -5, 1)
        put(hc, "2", A2_TWO, false)
    end

    local AURA_MODELS = {
        { id="aura1", name="천사 아우라 2", originalColor=C_PRIMARY,    buildFn=buildAuraModel1 },
        { id="aura2", name="천사 아우라 1",   originalColor=A2_COLOR.a,    buildFn=buildAuraModel2 },
    }

    local function findModel(id)
        for _, m in ipairs(AURA_MODELS) do if m.id == id then return m end end
    end

    local S = {
        modelId    = AURA_MODELS[1].id,
        enabled    = true,
        size       = 1.0,
        speed      = 1.0,
        glow       = 1.0,
        colorMode  = "Original Color",
        primary    = C_PRIMARY,
        secondary  = C_PRIMARY,
        transition = 1.0,
    }
    local controller = nil

    local function rebuildController()
        if controller then controller:destroy() end
        controller = nil
        local char = player.Character
        if not char or not char:FindFirstChild("HumanoidRootPart") then return end
        local model = findModel(S.modelId)
        if not model then return end
        controller = AuraController.new(char, model.originalColor, model.buildFn)
        local cs = controller.state
        cs.enabled, cs.size, cs.speed, cs.glow       = S.enabled, S.size, S.speed, S.glow
        cs.colorMode, cs.primary, cs.secondary       = S.colorMode, S.primary, S.secondary
        cs.transition                                = S.transition
        controller:applyEnabled(S.enabled)
        controller:applySize(S.size)
        controller:applySpeed(S.speed)
        controller:applyGlow(S.glow)
        if S.colorMode == "Original Color" then controller:applyOriginalColors()
        elseif S.colorMode == "Custom Color" then controller:applyColor(S.primary)
        elseif S.colorMode == "Gradient" then controller:applyColor(S.primary, S.secondary) end
    end

    RunService.RenderStepped:Connect(function(dt)
        if controller then controller:tick(dt) end
    end)

    player.CharacterAdded:Connect(function()
        task.wait(0.5)
        rebuildController()
    end)

    API.Aura = {
        S = S,
        models = AURA_MODELS,
        rebuild = rebuildController,
        getController = function() return controller end,
    }
end

do
    local HitSoundList = {
        {"TF2 타격음", 137392628136734},
        {"쇠 방망이 타격음", 114303603199822},
        {"네버루즈", 82938206376993},
        {"마인크래프트 타격음 1", 135478009117226},
        {"마인크래프트 타격음 2", 4018616850},
        {"MLG 타격음", 109817519733426},
        {"파아아 타격음", 139259088251978},
        {"엑스박스 라이브 알림음", 117934611310434},
        {"러스트", 1255040462},
        {"페이탈리티", 6534947869},
        {"스키트", 5633695679},
        {"픽", 1347140027},
        {"으스스한 종소리", 98025615996882},
    }

    local KillSoundList = {
        {"파아아", 93458245768554},
        {"에픽 킬 1", 87039942244697},
        {"에픽 킬 2", 75248488088600},
        {"웃음소리", 87825295777427},
        {"고양이 웃음 밈", 133312610824902},
        {"구피 웃음", 128132519337195},
        {"PVZ 웃음", 137716148492089},
        {"콜오브듀티 쾅", 7358219350},
        {"넌 바보야", 3200130016},
        {"으스스한 종소리", 98025615996882},
        {"바인 붐", 140367458608473},
        {"RDR2 낮은 명예", 126973996863873},
        {"나가", 138093000712523},
        {"설사 소리", 130990339683290},
        {"손오공 프라울러", 131169447699141},
        {"아이폰 딩동", 120612883125769},
        {"짖는 방귀", 124264573696620},
        {"엔리케", 129084748747846},
        {"페이탈리티 2", 97439296876895},
    }

    local customHit, customKill = false, false
    local currentHit, currentKill = nil, nil

    local function playId(id)
        local s = Instance.new("Sound")
        s.SoundId = "rbxassetid://" .. id
        s.Volume = 1
        s.Parent = workspace.CurrentCamera
        s:Play()
        Debris:AddItem(s, 5)
    end

    API.HitSoundList = HitSoundList
    API.KillSoundList = KillSoundList
    API.playHitSound = function()
        if customHit and currentHit then playId(currentHit) end
    end
    API.playKillSound = function()
        if customKill and currentKill then playId(currentKill) end
    end
    API.SetCustomHitSoundEnabled = function(v) customHit = v == true end
    API.SetCustomKillSoundEnabled = function(v) customKill = v == true end
    API.SetHitSound = function(v) currentHit = type(v) == "number" and v or nil end
    API.SetKillSound = function(v) currentKill = type(v) == "number" and v or nil end
end

do
    local currentTarget = nil
    local smoothedTargetPosition = nil

    local lastDbg = 0
    local function dbg(...)
        if not Settings.WallbangDebug then return end
        local now = os.clock()
        if now - lastDbg < 0.25 then return end
        lastDbg = now
        warn("[Hoshino 월뱅]", ...)
    end

    local friendCache, friendPending = {}, {}
    local function isFriend(plr)
        if not Settings.FriendCheck then return false end
        local cached = friendCache[plr.UserId]
        if cached ~= nil then return cached end
        if not friendPending[plr.UserId] then
            friendPending[plr.UserId] = true
            task.spawn(function()
                local ok, result = pcall(player.IsFriendsWith, player, plr.UserId)
                if ok then friendCache[plr.UserId] = (result == true) end
                friendPending[plr.UserId] = nil
            end)
        end
        return true
    end
    local MaxSmoothTime = 1.5

    local function fovBasicVisible()
        if not (Settings.Enabled and Settings.FOVEnabled) then return false end
        return Settings.FOVModel ~= "Glass" or API.FovGlassFailed == true
    end

    local fovGui = Instance.new("ScreenGui")
    fovGui.Name = "FOVGui"
    fovGui.ResetOnSpawn = false
    fovGui.IgnoreGuiInset = true
    fovGui.Parent = playerGui

    local fovCircle = Instance.new("Frame", fovGui)
    fovCircle.Size = UDim2.fromOffset(Settings.FOVRadius * 2, Settings.FOVRadius * 2)
    fovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
    fovCircle.Position = UDim2.new(0.5, 0, 0.5, 0)
    fovCircle.BackgroundTransparency = 1
    fovCircle.BorderSizePixel = 0
    Instance.new("UICorner", fovCircle).CornerRadius = UDim.new(1, 0)
    local fovStroke = Instance.new("UIStroke", fovCircle)
    fovStroke.Color = Settings.FOVColor
    fovStroke.Thickness = Settings.FOVThickness
    fovCircle.Visible = fovBasicVisible()

    local function getFovCenter()
        local cam = workspace.CurrentCamera
        local viewport = cam and cam.ViewportSize or Vector2.zero
        if UserInputService:GetLastInputType() == Enum.UserInputType.Touch
            or (UserInputService.TouchEnabled and not UserInputService.MouseEnabled) then
            return viewport / 2
        end
        return UserInputService:GetMouseLocation()
    end
    API.GetFovCenter = getFovCenter

    local function updateFOVPosition()
        local p = getFovCenter()
        fovCircle.Position = UDim2.fromOffset(p.X, p.Y)
    end

    local function isVisible(targetCharacter)
        if not targetCharacter then return false end
        local targetHRP = targetCharacter:FindFirstChild("HumanoidRootPart")
        if not targetHRP then return false end
        local localChar = player.Character
        local localHRP = localChar and localChar:FindFirstChild("HumanoidRootPart")
        if not localHRP then return false end
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { localChar, targetCharacter }
        return workspace:Raycast(targetHRP.Position, localHRP.Position - targetHRP.Position, params) == nil
    end

    local function isValidTarget(plr, skipVisible)
        if not plr or plr == player then return false end
        if not plr.Character then return false end

        for _, name in ipairs(Settings.IgnoreTargets) do
            if plr.Name == name then return false end
        end

        local hum = plr.Character:FindFirstChildOfClass("Humanoid")
        local hrp = plr.Character:FindFirstChild("HumanoidRootPart")
        if not hum or hum.Health <= 0 or not hrp then return false end

        if isFriend(plr) then return false end

        if Settings.TeamCheck and player.Team and plr.Team == player.Team then return false end

        if plr.Team and not Settings.TargetTeams[plr.Team.Name] then return false end

        if Settings.SilentAimRange then
            local localRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
            if localRoot and (hrp.Position - localRoot.Position).Magnitude > Settings.SilentAimRange then
                return false
            end
        end

        if Settings.ForceFieldCheck and plr.Character:FindFirstChildOfClass("ForceField") then return false end

        if Settings.HostileCheck or Settings.TrespassCheck then
            local localTeam = player.Team and player.Team.Name
            local targetTeam = plr.Team and plr.Team.Name
            if (localTeam == "Guards" or localTeam == "Criminals") and targetTeam == "Inmates" then
                local hostile = plr.Character:GetAttribute("Hostile")
                local trespass = plr.Character:GetAttribute("Trespassing")
                if Settings.HostileCheck and Settings.TrespassCheck then
                    if not hostile and not trespass then return false end
                elseif Settings.HostileCheck then
                    if not hostile then return false end
                elseif Settings.TrespassCheck then
                    if not trespass then return false end
                end
            end
        end

        if Settings.VisibleCheck and not skipVisible and not Settings.WallbangEnabled and not isVisible(plr.Character) then return false end

        return true
    end

    local RandomPartNames = {"Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg", "HumanoidRootPart"}
    local CurrentRandomPart = "HumanoidRootPart"

    task.spawn(function()
        while true do
            if Settings.TargetPart == "Random" then
                CurrentRandomPart = RandomPartNames[math.random(1, #RandomPartNames)]
            end
            task.wait(0.5)
        end
    end)

    local function findTargetPart(plr)
        local name = Settings.TargetPart == "Random" and CurrentRandomPart or Settings.TargetPart
        return plr.Character:FindFirstChild(name) or plr.Character:FindFirstChild("HumanoidRootPart")
    end

    local function screenDistance(part)
        local cam = workspace.CurrentCamera
        if not cam then return nil end
        local screenPos, onScreen = cam:WorldToViewportPoint(part.Position)
        if not onScreen then return nil end
        return (Vector2.new(screenPos.X, screenPos.Y) - getFovCenter()).Magnitude
    end

    local function getClosestTarget()
        if #Settings.TargetOnPlayer > 0 then
            local best, bestDist = nil, math.huge
            for _, name in ipairs(Settings.TargetOnPlayer) do
                local plr = Players:FindFirstChild(name)
                if plr and isValidTarget(plr) then
                    local part = findTargetPart(plr)
                    if part then
                        local d = screenDistance(part)
                        if d and d < bestDist then best, bestDist = part, d end
                    end
                end
            end
            return best
        end

        local localRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if not localRoot then return nil end

        local closest, shortest = nil, math.huge
        for _, plr in ipairs(Players:GetPlayers()) do
            if isValidTarget(plr) then
                local part = findTargetPart(plr)
                if part then
                    local worldDist = (part.Position - localRoot.Position).Magnitude
                    if Settings.AimMode == "Distance" then
                        if worldDist < shortest then closest, shortest = part, worldDist end
                    else
                        local d = screenDistance(part)
                        if d and d <= Settings.FOVRadius and d < shortest then
                            closest, shortest = part, d
                        end
                    end
                end
            end
        end
        return closest
    end

    local ExpectedArguments = {
        FindPartOnRayWithIgnoreList = { ArgCountRequired = 3, Args = { "Instance", "Ray", "table", "boolean", "boolean" } },
        FindPartOnRayWithWhitelist = { ArgCountRequired = 3, Args = { "Instance", "Ray", "table", "boolean" } },
        FindPartOnRay = { ArgCountRequired = 2, Args = { "Instance", "Ray", "Instance", "boolean", "boolean" } },
        Raycast = { ArgCountRequired = 3, Args = { "Instance", "Vector3", "Vector3", "RaycastParams" } },
    }

    local function CalculateChance(percentage)
        if percentage >= 100 then return true end
        if percentage <= 0 then return false end
        return math.random() * 100 < percentage
    end

    local function ValidateArguments(args, rayMethod)
        if #args < rayMethod.ArgCountRequired then return false end
        local matches = 0
        for pos, argument in next, args do
            if typeof(argument) == rayMethod.Args[pos] then matches = matches + 1 end
        end
        return matches >= rayMethod.ArgCountRequired
    end

    local function getSpreadDirection(origin, originalDirection, hitPart)
        if typeof(hitPart) ~= "Instance" or not hitPart.Parent then return originalDirection end

        local originalDistance = originalDirection.Magnitude
        if originalDistance == 0 then originalDistance = 1000 end

        local spread = Settings.AimSpread
        local offset = Vector3.zero
        if spread > 0 then
            local size = hitPart.Size
            offset = Vector3.new(
                (math.random() - 0.5) * size.X * spread,
                (math.random() - 0.5) * size.Y * spread,
                (math.random() - 0.5) * size.Z * spread)
        end

        local basePosition = (Settings.Smoothing > 0 and smoothedTargetPosition) or hitPart.Position
        if Settings.AimPrediction > 0 then
            basePosition = basePosition + hitPart.AssemblyLinearVelocity * Settings.AimPrediction
        end
        local newDirection = (basePosition + offset) - origin
        local newDistance = newDirection.Magnitude
        if newDistance == 0 then return originalDirection end

        return newDirection.Unit * math.max(originalDistance, newDistance + 25)
    end

    local function getRedirectedDirection(origin, originalDirection)
        if currentTarget and currentTarget.Parent then
            return getSpreadDirection(origin, originalDirection, currentTarget)
        end
        return nil
    end

    local function registerHit(result)
        if not result then return end
        local hitPart
        if typeof(result) == "Instance" then
            hitPart = result
        elseif typeof(result) == "table" and result.Instance then
            hitPart = result.Instance
        end
        if not hitPart or not hitPart:IsA("BasePart") then return end

        local char = hitPart:FindFirstAncestorOfClass("Model")
        if not char then return end

        local hitPlayer = Players:GetPlayerFromCharacter(char)
        if not hitPlayer or hitPlayer == player then return end

        if Settings.HitLogsEnabled then
            notify("타격 로그", hitPlayer.Name .. " 님을 맞혔습니다", "Success")
        end

        API.playHitSound()
    end

    local function looksLikeShot(arguments, method, origin, originalDirection)
        local localChar = player.Character
        if not localChar then return false end

        local rayLength = originalDirection and originalDirection.Magnitude or 0

        if origin and (origin - camera.CFrame.Position).Magnitude <= 2 and rayLength < 30 then
            return false
        end

        local ignoreList = nil
        if method == "Raycast" then
            local params = arguments[4]
            if typeof(params) == "RaycastParams" then ignoreList = params.FilterDescendantsInstances end
        elseif method == "FindPartOnRayWithIgnoreList" then
            if typeof(arguments[3]) == "table" then ignoreList = arguments[3] end
        elseif method == "FindPartOnRay" or method == "findPartOnRay" then
            if typeof(arguments[3]) == "table" then
                ignoreList = arguments[3]
            elseif typeof(arguments[4]) == "table" then
                ignoreList = arguments[4]
            end
        end

        if ignoreList then
            for _, inst in next, ignoreList do
                if inst == localChar then return true end
            end
        end

        if origin and (origin - camera.CFrame.Position).Magnitude <= 2 then return true end

        return false
    end

    local function isCameraCaller()
        if getcallingscript then
            local ok, scr = pcall(getcallingscript)
            if ok and typeof(scr) == "Instance" then
                if scr.Name == "PlayerModule" or scr:FindFirstAncestor("PlayerModule") or scr:FindFirstAncestor("PlayerScripts") then
                    return true
                end
            end
        end
        local ok, tb = pcall(debug.traceback)
        if ok and type(tb) == "string" and (tb:find("PlayerModule", 1, true) or tb:find("CameraModule", 1, true)) then
            return true
        end
        return false
    end

    local function isLocalPlayerShooting(arguments, method, origin, originalDirection)
        local localChar = player.Character
        if not localChar then return false end

        local tool = localChar:FindFirstChildOfClass("Tool")
        if not tool or not tool:FindFirstChild("Muzzle") then return false end
        if not looksLikeShot(arguments, method, origin, originalDirection) then return false end
        if isCameraCaller() then return false end
        return true
    end

    local function tryGetOriginDirection(method, arguments)
        if method == "FindPartOnRayWithIgnoreList" or method == "FindPartOnRayWithWhitelist"
            or method == "FindPartOnRay" or method == "findPartOnRay" then
            local ray = arguments[2]
            if typeof(ray) == "Ray" then return ray.Origin, ray.Direction end
        elseif method == "Raycast" then
            local o, d = arguments[2], arguments[3]
            if typeof(o) == "Vector3" and typeof(d) == "Vector3" then return o, d end
        end
        return nil, nil
    end

    local function getWallbangModels()
        local models = {}
        local only = Settings.TargetOnPlayer
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= player and (#only == 0 or table.find(only, plr.Name)) and isValidTarget(plr, true) then
                models[#models + 1] = plr.Character
            end
        end
        return models
    end
    API.getWallbangModels = getWallbangModels

    local function castThroughWalls(method, arguments)
        local models = getWallbangModels()
        if #models == 0 then return nil end

        if method == "Raycast" then
            local origin, direction, params = arguments[2], arguments[3], arguments[4]
            if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" or typeof(params) ~= "RaycastParams" then
                return nil
            end
            local filter = RaycastParams.new()
            filter.FilterType = Enum.RaycastFilterType.Include
            filter.FilterDescendantsInstances = models
            filter.CollisionGroup = params.CollisionGroup
            filter.IgnoreWater = params.IgnoreWater
            filter.RespectCanCollide = params.RespectCanCollide
            local ok, result = pcall(workspace.Raycast, workspace, origin, direction, filter)
            if ok and result then return table.pack(result) end
            return nil
        end

        local ray = arguments[2]
        if typeof(ray) ~= "Ray" then return nil end
        local ignoreWater = (method == "FindPartOnRayWithWhitelist") and arguments[4] or arguments[5]
        local ok, part, position, normal, material = pcall(
            workspace.FindPartOnRayWithWhitelist, workspace, ray, models, ignoreWater == true)
        if ok and part then return table.pack(part, position, normal, material) end
        return nil
    end

    local function castInclude(origin, direction, models)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Include
        params.FilterDescendantsInstances = models
        for _, group in ipairs({ "ClientBullet", "Default" }) do
            if pcall(function() params.CollisionGroup = group end) then
                local ok, result = pcall(workspace.Raycast, workspace, origin, direction, params)
                if ok and result then return result end
            end
        end
        return nil
    end

    local function isEnemyHit(inst, models)
        if typeof(inst) ~= "Instance" then return false end
        for _, m in ipairs(models) do
            if inst:IsDescendantOf(m) then return true end
        end
        return false
    end

    local function wallbangBulletData(bulletData)
        if type(bulletData) ~= "table" then return nil end
        local models = getWallbangModels()
        if #models == 0 then return nil end
        local target = (Settings.Enabled and currentTarget and currentTarget.Parent) and currentTarget or nil
        local out, changed = table.clone(bulletData), false
        for i, pellet in next, bulletData do
            if type(pellet) == "table" then
                local origin, hitPos, hitInst = pellet[1], pellet[2], pellet[3]
                if typeof(origin) == "Vector3" and typeof(hitPos) == "Vector3" and not isEnemyHit(hitInst, models) then
                    local direction
                    if target then
                        local toTarget = target.Position - origin
                        if toTarget.Magnitude > 0 then direction = toTarget.Unit * (toTarget.Magnitude + 5) end
                    else
                        local line = hitPos - origin
                        if line.Magnitude > 0 then
                            direction = line.Unit * math.max(line.Magnitude, Settings.SilentAimRange or 500)
                        end
                    end
                    local result = direction and castInclude(origin, direction, models)
                    if result then
                        local np = table.clone(pellet)
                        np[2], np[3] = result.Position, result.Instance
                        out[i] = np
                        changed = true
                        dbg("탄 교정:", tostring(hitInst), "->", result.Instance:GetFullName())
                    else
                        dbg("교정 실패(선 위에 적 없음/충돌그룹 불일치?)", tostring(hitInst))
                    end
                end
            end
        end
        return changed and out or nil
    end

    local watchedMethods = {
        Play = true,
        FireServer = true,
        Raycast = true,
        FindPartOnRay = true,
        findPartOnRay = true,
        FindPartOnRayWithIgnoreList = true,
        FindPartOnRayWithWhitelist = true,
    }

    local oldNamecall

    local function passthrough(method, ...)
        setnamecallmethod(method)
        return oldNamecall(...)
    end

    local function handleSoundPlay(method, ...)
        local self = ...
        if typeof(self) == "Instance" and self.ClassName == "Sound" and not checkcaller() then
            local tool = self.Parent and self.Parent.Parent
            local localChar = player.Character
            if localChar and tool and tool.Parent == localChar and tool.ClassName == "Tool" and tool:GetAttribute("ToolType") == "Gun" then
                local soundClone = self:Clone()
                soundClone.Parent = workspace.CurrentCamera
                soundClone.Playing = true
                task.delay(5, soundClone.Destroy, soundClone)
                return
            end
        end
        return passthrough(method, ...)
    end

    local function analyzeShoot(...)
        local count = select("#", ...)
        local arguments = { ... }
        local patched = false

        if Settings.WallbangEnabled and not checkcaller() and not API.State.AutoShootRaycastInProgress then
            local corrected = wallbangBulletData(arguments[2])
            if corrected then
                arguments[2] = corrected
                patched = true
            end
        end

        local bulletData = arguments[2]
        local firstPellet = type(bulletData) == "table" and bulletData[1] or nil
        local hitInstance = firstPellet and firstPellet[3] or nil
        task.defer(function()
            local ok, valid = pcall(function()
                return hitInstance and typeof(hitInstance) == "Instance" and hitInstance.Parent and hitInstance.Name ~= "" and hitInstance
            end)
            if ok and valid then registerHit(valid) end
        end)

        if patched then return arguments, count end
        return nil, count
    end

    local function handleShoot(method, ...)
        local self = ...
        local shootRemote = API.Remotes.Shoot
        if not (shootRemote and self == shootRemote) then return passthrough(method, ...) end
        local ok, arguments, count = pcall(analyzeShoot, ...)
        if ok and arguments then return passthrough(method, table.unpack(arguments, 1, count)) end
        return passthrough(method, ...)
    end

    local function analyzeRaycast(method, ...)
        local self = ...
        if self ~= workspace or checkcaller() then return nil end

        local count = select("#", ...)
        local arguments = { ... }
        local origin, direction = tryGetOriginDirection(method, arguments)
        if not (origin and direction and isLocalPlayerShooting(arguments, method, origin, direction)) then
            return nil
        end

        if Settings.Enabled and (Settings.WallbangEnabled or Settings.Method:lower() == method:lower())
            and not API.State.AutoShootRaycastInProgress and CalculateChance(Settings.HitChance) then
            if method == "FindPartOnRayWithIgnoreList" and ValidateArguments(arguments, ExpectedArguments.FindPartOnRayWithIgnoreList) then
                local d = getRedirectedDirection(origin, direction)
                if d then arguments[2] = Ray.new(origin, d) end
            elseif method == "FindPartOnRayWithWhitelist" and ValidateArguments(arguments, ExpectedArguments.FindPartOnRayWithWhitelist) then
                local d = getRedirectedDirection(origin, direction)
                if d then arguments[2] = Ray.new(origin, d) end
            elseif (method == "FindPartOnRay" or method == "findPartOnRay") and ValidateArguments(arguments, ExpectedArguments.FindPartOnRay) then
                local d = getRedirectedDirection(origin, direction)
                if d then arguments[2] = Ray.new(origin, d) end
            elseif method == "Raycast" and ValidateArguments(arguments, ExpectedArguments.Raycast) then
                local d = getRedirectedDirection(origin, direction)
                if d then arguments[3] = d end
            end
        end

        if Settings.WallbangEnabled and not API.State.AutoShootRaycastInProgress then
            local wall = castThroughWalls(method, arguments)
            if wall then
                dbg("레이 교정:", method, typeof(wall[1]) == "Instance" and wall[1]:GetFullName() or (wall[1] and wall[1].Instance and wall[1].Instance:GetFullName()) or "?")
                return "result", wall
            end
            dbg("레이 통과 못함(선 위에 적 없음):", method)
        end

        return "args", arguments, count
    end

    local function handleRaycast(method, ...)
        local ok, mode, payload, count = pcall(analyzeRaycast, method, ...)
        if ok then
            if mode == "result" then return table.unpack(payload, 1, payload.n) end
            if mode == "args" then return passthrough(method, table.unpack(payload, 1, count)) end
        end
        return passthrough(method, ...)
    end

    oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(...)
        local method = getnamecallmethod()
        if not watchedMethods[method] then return oldNamecall(...) end
        if method == "Play" then return handleSoundPlay(method, ...) end
        if method == "FireServer" then return handleShoot(method, ...) end
        return handleRaycast(method, ...)
    end))

    local lastTargetPart, lastTargetSeen = nil, 0
    task.spawn(function()
        while task.wait(0.03) do
            if Settings.Enabled then
                local found = getClosestTarget()
                if found then
                    lastTargetPart, lastTargetSeen = found, os.clock()
                    currentTarget = found
                elseif lastTargetPart and lastTargetPart.Parent and os.clock() - lastTargetSeen <= Settings.TargetGrace then
                    local hum = lastTargetPart.Parent:FindFirstChildOfClass("Humanoid")
                    currentTarget = (hum and hum.Health > 0) and lastTargetPart or nil
                else
                    currentTarget = nil
                    lastTargetPart = nil
                end
            else
                currentTarget = nil
                lastTargetPart = nil
            end
        end
    end)

    local defaultCameraFOV = camera.FieldOfView
    local cameraFOVApplied = false

    local lastDiameter, lastThickness
    RunService.RenderStepped:Connect(function(deltaTime)
        local cam = workspace.CurrentCamera
        if cam then
            if Settings.CameraFOVEnabled then
                cam.FieldOfView = Settings.CameraFOV
                cameraFOVApplied = true
            elseif cameraFOVApplied then
                cam.FieldOfView = defaultCameraFOV
                cameraFOVApplied = false
            end
        end

        updateFOVPosition()
        local visible = fovBasicVisible()
        if fovCircle.Visible ~= visible then fovCircle.Visible = visible end
        local diameter = Settings.FOVRadius * 2
        if lastDiameter ~= diameter then
            lastDiameter = diameter
            fovCircle.Size = UDim2.fromOffset(diameter, diameter)
        end
        if lastThickness ~= Settings.FOVThickness then
            lastThickness = Settings.FOVThickness
            fovStroke.Thickness = lastThickness
        end

        if Settings.Enabled and currentTarget and currentTarget.Parent then
            if not smoothedTargetPosition then
                smoothedTargetPosition = currentTarget.Position
            else
                local tau = Settings.Smoothing * MaxSmoothTime
                local alpha = 1
                if tau > 0.0001 then alpha = 1 - math.exp(-deltaTime / tau) end
                smoothedTargetPosition = smoothedTargetPosition:Lerp(currentTarget.Position, alpha)
            end
        else
            smoothedTargetPosition = nil
        end
    end)

    UserInputService.InputBegan:Connect(function(input, processed)
        if processed then return end
        if input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.LeftControl then
            Settings.Enabled = not Settings.Enabled
            fovCircle.Visible = fovBasicVisible()
            if not Settings.Enabled then
                currentTarget = nil
                smoothedTargetPosition = nil
            end
        end
    end)

    local function splitNames(text)
        local out = {}
        for name in tostring(text):gmatch("[^,]+") do
            name = name:match("^%s*(.-)%s*$")
            if name ~= "" then out[#out + 1] = name end
        end
        return out
    end

    API.getCurrentTarget = function() return currentTarget end
    API.getRedirectedDirection = getRedirectedDirection
    API.SetFOVColor = function(c)
        Settings.FOVColor = c
        fovStroke.Color = c
    end
    API.SetTargetPlayers = function(text) Settings.TargetOnPlayer = splitNames(text) end
    API.SetIgnorePlayers = function(text) Settings.IgnoreTargets = splitNames(text) end
end

do
    local tracerBeams = {}

    local function removeTracerBeam(plr)
        local data = tracerBeams[plr]
        if data then
            if data.Beam then data.Beam:Destroy() end
            if data.Start then data.Start:Destroy() end
            if data.End then data.End:Destroy() end
            tracerBeams[plr] = nil
        end
    end

    local function removeAllTracerBeams()
        for plr in pairs(tracerBeams) do removeTracerBeam(plr) end
    end

    local function teamColorOf(plr, fallback)
        if plr.TeamColor then return plr.TeamColor.Color end
        if plr.Team and plr.Team.TeamColor then return plr.Team.TeamColor.Color end
        return fallback
    end

    local function getCurrentTargetPlayer()
        local target = API.getCurrentTarget()
        if Settings.Enabled and target and target.Parent and target.Parent:IsA("Model") then
            return Players:GetPlayerFromCharacter(target.Parent)
        end
        return nil
    end

    local function updateTracerBeam(plr)
        local char = plr.Character
        local localChar = player.Character
        local localHRP = localChar and localChar:FindFirstChild("HumanoidRootPart")
        local targetHRP = char and char:FindFirstChild("HumanoidRootPart")

        if not char or not localHRP or not targetHRP then
            removeTracerBeam(plr)
            return
        end

        local data = tracerBeams[plr]
        if data and (data.Start.Parent ~= localHRP or data.End.Parent ~= targetHRP) then
            removeTracerBeam(plr)
            data = nil
        end

        if not data then
            local a0 = Instance.new("Attachment")
            a0.Parent = localHRP
            local a1 = Instance.new("Attachment")
            a1.Parent = targetHRP
            local beam = Instance.new("Beam")
            beam.Name = "TracerBeam"
            beam.Attachment0 = a0
            beam.Attachment1 = a1
            beam.FaceCamera = true
            beam.Parent = targetHRP
            data = { Beam = beam, Start = a0, End = a1 }
            tracerBeams[plr] = data
        end

        local color = Settings.TracerColor
        local target = API.getCurrentTarget()
        if not (target and target.Parent and target.Parent == char) then
            color = teamColorOf(plr, Settings.TracerColor)
        end
        data.Beam.Color = ColorSequence.new(color)
        data.Beam.Width0 = Settings.TracerThickness
        data.Beam.Width1 = Settings.TracerThickness
        data.Beam.Enabled = true
    end

    local function isAlive(plr)
        local char = plr.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        return char and hum and hum.Health > 0
    end

    local function updateAllTracerBeams()
        if not Settings.ESPEnabled or not Settings.TracerESPEnabled then
            removeAllTracerBeams()
            return
        end

        local targetPlayer = Settings.TracerTargetOnly and getCurrentTargetPlayer() or nil

        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= player then
                if Settings.TracerTargetOnly and plr ~= targetPlayer then
                    removeTracerBeam(plr)
                elseif isAlive(plr) then
                    updateTracerBeam(plr)
                else
                    removeTracerBeam(plr)
                end
            end
        end

        for plr in pairs(tracerBeams) do
            if not plr.Parent or plr == player then removeTracerBeam(plr) end
        end
    end

    local lastTargetPlayer = nil

    local function applyESP(plr)
        if plr == player then return end
        local char = plr.Character
        if not char then return end
        local humanoid = char:FindFirstChildOfClass("Humanoid")
        if not humanoid or humanoid.Health <= 0 then return end

        local teamColor = teamColorOf(plr, Color3.fromRGB(255, 0, 0))

        local highlight = char:FindFirstChild("ESPHighlight")
        if not highlight then
            highlight = Instance.new("Highlight", char)
            highlight.Name = "ESPHighlight"
        end
        highlight.FillColor = teamColor
        highlight.FillTransparency = 0.85
        highlight.OutlineColor = teamColor
        highlight.OutlineTransparency = 0

        local head = char:FindFirstChild("Head")
        if head then
            local billboard = head:FindFirstChild("ESPNameTag")
            if not Settings.ESPNamesEnabled then
                if billboard then billboard:Destroy() end
            elseif not billboard then
                billboard = Instance.new("BillboardGui", head)
                billboard.Name = "ESPNameTag"
                billboard.Size = UDim2.new(0, 200, 0, 30)
                billboard.StudsOffset = Vector3.new(0, 2.5, 0)
                billboard.AlwaysOnTop = true
                local label = Instance.new("TextLabel", billboard)
                label.Name = "NameLabel"
                label.BackgroundTransparency = 1
                label.Size = UDim2.new(1, 0, 1, 0)
                label.Text = plr.DisplayName .. " (@" .. plr.Name .. ")"
                label.TextColor3 = Settings.ESPTextColor
                label.Font = Enum.Font.GothamBold
                label.TextSize = Settings.ESPNameTextSize
                label.TextStrokeTransparency = 0
                label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
            end
        end
    end

    local function removeESP(plr)
        if plr.Character then
            local highlight = plr.Character:FindFirstChild("ESPHighlight")
            if highlight then highlight:Destroy() end
            local head = plr.Character:FindFirstChild("Head")
            if head then
                local a = head:FindFirstChild("ESPNameTag")
                if a then a:Destroy() end
                local b = head:FindFirstChild("ESPTargetNameTag")
                if b then b:Destroy() end
            end
        end
    end

    local function updateESP()
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= player then
                if Settings.ESPEnabled then applyESP(plr) else removeESP(plr) end
            end
        end
    end

    local function resetAllHighlights()
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= player and plr.Character then
                local highlight = plr.Character:FindFirstChild("ESPHighlight")
                if highlight and highlight:IsA("Highlight") then
                    local c = teamColorOf(plr, Color3.fromRGB(255, 0, 0))
                    highlight.FillColor = c
                    highlight.OutlineColor = c
                    highlight.FillTransparency = 0.85
                    highlight.OutlineTransparency = 0
                end

                local head = plr.Character:FindFirstChild("Head")
                local billboard = head and head:FindFirstChild("ESPNameTag")
                if billboard then
                    local label = billboard:FindFirstChild("NameLabel") or billboard:FindFirstChildOfClass("TextLabel")
                    if label then
                        label.TextColor3 = Settings.ESPTextColor
                        label.TextSize = Settings.ESPNameTextSize
                        label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
                    end
                end
            end
        end
    end

    local function highlightTarget(targetPlayer)
        if not targetPlayer or not targetPlayer.Character then return end
        local highlight = targetPlayer.Character:FindFirstChild("ESPHighlight")
        if highlight and highlight:IsA("Highlight") then
            highlight.FillColor = Settings.ESPTargetColor
            highlight.OutlineColor = Settings.ESPTargetColor
            highlight.FillTransparency = 0.65
            highlight.OutlineTransparency = 0
        end
    end

    local function updateTargetNameTag(targetPlayer)
        if lastTargetPlayer and lastTargetPlayer ~= targetPlayer and lastTargetPlayer.Character then
            local oldHead = lastTargetPlayer.Character:FindFirstChild("Head")
            local old = oldHead and oldHead:FindFirstChild("ESPTargetNameTag")
            if old then old:Destroy() end
        end

        if not targetPlayer or not targetPlayer.Character then return end
        local head = targetPlayer.Character:FindFirstChild("Head")
        if not head then return end

        local billboard = head:FindFirstChild("ESPTargetNameTag")
        if not Settings.ESPTargetNameEnabled then
            if billboard then billboard:Destroy() end
            return
        end

        if not billboard then
            billboard = Instance.new("BillboardGui")
            billboard.Name = "ESPTargetNameTag"
            billboard.Size = UDim2.new(0, 200, 0, 30)
            billboard.StudsOffset = Vector3.new(0, 1.5, 0)
            billboard.AlwaysOnTop = true
            billboard.Parent = head
            local label = Instance.new("TextLabel")
            label.Name = "TargetLabel"
            label.BackgroundTransparency = 1
            label.Size = UDim2.new(1, 0, 1, 0)
            label.Font = Enum.Font.GothamBold
            label.TextStrokeTransparency = 0
            label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
            label.Parent = billboard
        end
        local label = billboard:FindFirstChild("TargetLabel")
        if label then
            label.TextColor3 = Settings.ESPTargetTextColor
            label.TextSize = Settings.ESPTargetNameTextSize
            label.Text = Settings.TargetCustomText
        end
    end

    RunService.RenderStepped:Connect(function()
        updateAllTracerBeams()
        if Settings.ESPEnabled then
            resetAllHighlights()
            local targetPlayer = getCurrentTargetPlayer()
            if targetPlayer and targetPlayer.Character then highlightTarget(targetPlayer) end
            updateTargetNameTag(targetPlayer)
            lastTargetPlayer = targetPlayer
        end
    end)

    task.spawn(function()
        while task.wait(0.5) do
            if Settings.ESPEnabled then
                for _, plr in ipairs(Players:GetPlayers()) do
                    if plr ~= player and plr.Character then
                        if isAlive(plr) then applyESP(plr) else removeESP(plr) end
                    end
                end
            end
        end
    end)

    local function watchPlayer(plr)
        plr.CharacterAdded:Connect(function()
            if Settings.ESPEnabled then
                task.wait(0.5)
                applyESP(plr)
            end
        end)
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= player then watchPlayer(plr) end
    end
    Players.PlayerAdded:Connect(watchPlayer)

    Players.PlayerRemoving:Connect(function(plr)
        removeESP(plr)
        removeTracerBeam(plr)
    end)

    player.CharacterAdded:Connect(function()
        camera.CameraType = Enum.CameraType.Custom
        if Settings.ESPEnabled then
            task.wait(0.5)
            updateESP()
        end
    end)

    API.SetESPEnabled = function(v)
        Settings.ESPEnabled = v == true
        updateESP()
    end
    API.SetTargetCustomText = function(text)
        if not text or text == "" then text = "대상" end
        Settings.TargetCustomText = text
    end
    API.RefreshESPNames = function()
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= player and plr.Character then
                local head = plr.Character:FindFirstChild("Head")
                local billboard = head and head:FindFirstChild("ESPNameTag")
                if billboard then billboard:Destroy() end
            end
        end
        if Settings.ESPEnabled then updateESP() end
    end
end

do
    local function getEquippedWeapon()
        local char = player.Character
        if not char then return nil end
        for _, child in ipairs(char:GetChildren()) do
            if child:IsA("Tool") then return child end
        end
        return nil
    end

    local function updateAmmoLabel(weapon, currentAmmo)
        local ok, gunFrame = pcall(function()
            return player.PlayerGui:WaitForChild("Home", 3)
                :WaitForChild("hud", 3)
                :WaitForChild("BottomRightFrame", 3)
                :WaitForChild("GunFrame", 3)
        end)
        if not ok or not gunFrame then return end

        local bulletsLabel = gunFrame:FindFirstChild("BulletsLabel")
        if not bulletsLabel then return end

        if weapon:GetAttribute("Behavior") == "Sniper" then
            bulletsLabel.Text = currentAmmo .. " | " .. (weapon:GetAttribute("StoredAmmo") or 0)
        else
            bulletsLabel.Text = currentAmmo .. "/" .. (weapon:GetAttribute("MaxAmmo") or currentAmmo)
        end
    end

    API.getEquippedWeapon = getEquippedWeapon
    API.updateAmmoLabel = updateAmmoLabel

    local GunTracers = nil
    task.spawn(function()
        local sharedModules = ReplicatedStorage:WaitForChild("SharedModules", 10)
        local module = sharedModules and sharedModules:WaitForChild("GunTracers", 5)
        if module then
            local ok, result = pcall(require, module)
            if ok then GunTracers = result end
        end
    end)

    local autoShootParams = RaycastParams.new()
    autoShootParams.FilterType = Enum.RaycastFilterType.Exclude
    autoShootParams.CollisionGroup = "ClientBullet"

    local wallbangParams = RaycastParams.new()
    wallbangParams.FilterType = Enum.RaycastFilterType.Include
    wallbangParams.CollisionGroup = "ClientBullet"

    local lastAutoShotByWeapon = {}

    local function castPelletRay(weapon, origin, aimPoint, spreadRadius)
        local roll = math.random()
        local behavior = weapon:GetAttribute("Behavior")
        if behavior == "Sniper" or behavior == "Shotgun" then roll = math.sqrt(roll) end

        local range = weapon:GetAttribute("Range") or 1000
        local lookCFrame = CFrame.new(origin, aimPoint)
        local rollAngle = 360 - 720 * math.random()
        local direction = (lookCFrame * CFrame.Angles(0, 0, math.rad(rollAngle)) * CFrame.Angles(0, roll * spreadRadius, 0)).LookVector * range

        API.State.AutoShootRaycastInProgress = true
        local result
        if Settings.WallbangEnabled then
            local models = API.getWallbangModels()
            if #models > 0 then
                wallbangParams.FilterDescendantsInstances = models
                result = workspace:Raycast(origin, direction, wallbangParams)
            end
        end
        if not result then result = workspace:Raycast(origin, direction, autoShootParams) end
        API.State.AutoShootRaycastInProgress = false

        local hitInstance = result and result.Instance or nil
        local hitPosition = result and result.Position or (origin + direction)
        return hitInstance, hitPosition
    end

    local function performAutoShot(weapon)
        local shootRemote = API.Remotes.Shoot
        local target = API.getCurrentTarget()
        if not weapon or not shootRemote then return end
        if not target or not target.Parent then return end

        local behavior = weapon:GetAttribute("Behavior")
        local reloadSession = weapon:GetAttribute("Local_ReloadSession") or 0
        local currentAmmo = weapon:GetAttribute("Local_CurrentAmmo") or 0
        if reloadSession ~= 0 or currentAmmo <= 0 then return end

        local char = player.Character
        local head = char and char:FindFirstChild("Head")
        if not head then return end

        local origin = head.Position
        autoShootParams.FilterDescendantsInstances = { char }

        local aimPoint = target.Position
        local redirected = API.getRedirectedDirection(origin, aimPoint - origin)
        if redirected then aimPoint = origin + redirected end

        local projectileCount = weapon:GetAttribute("ProjectileCount") or 1
        local spreadRadius = weapon:GetAttribute("SpreadRadius") or 0

        local muzzle = weapon:FindFirstChild("Muzzle")
        local muzzlePos = muzzle and muzzle.Position or origin

        local bulletData = {}
        for _ = 1, projectileCount do
            local hitInstance, hitPosition = castPelletRay(weapon, origin, aimPoint, spreadRadius)
            table.insert(bulletData, { origin, hitPosition, hitInstance })

            if GunTracers then
                pcall(function()
                    if behavior == "Sniper" then
                        GunTracers.createSniper(muzzlePos, hitPosition)
                    elseif behavior == "Taser" then
                        GunTracers.createTaser(muzzlePos, hitPosition)
                    else
                        GunTracers.createBullet(muzzlePos, hitPosition)
                    end
                end)
            end
        end

        shootRemote:FireServer(bulletData)

        local newAmmo = currentAmmo - 1
        weapon:SetAttribute("Local_CurrentAmmo", newAmmo)
        updateAmmoLabel(weapon, newAmmo)

        pcall(function()
            local handle = weapon:FindFirstChild("Handle")
            if handle then
                local shootSound = handle:FindFirstChild("ShootSound")
                if shootSound then
                    local cloned = shootSound:Clone()
                    cloned.Parent = handle
                    cloned:Play()
                    Debris:AddItem(cloned, 5)
                end
                local flare = handle:FindFirstChild("Flare")
                if flare then
                    flare.Enabled = true
                    task.delay(0.05, function()
                        if flare then flare.Enabled = false end
                    end)
                end
            end
        end)
    end

    RunService.Heartbeat:Connect(function()
        if not API.Remotes.Shoot then return end
        if not Settings.Enabled or not Settings.Autoshoot then return end
        local target = API.getCurrentTarget()
        if not target or not target.Parent then return end

        local char = player.Character
        local myHumanoid = char and char:FindFirstChildOfClass("Humanoid")
        if not myHumanoid or myHumanoid.Health <= 0 then return end

        local weapon = getEquippedWeapon()
        if not weapon then return end

        local fireRate = weapon:GetAttribute("FireRate") or 0.1
        if not weapon:GetAttribute("AutoFire") then fireRate = fireRate * 1.5 end
        if weapon.Name == "Remington 870" then fireRate = 0.45 end

        local lastShotTime = lastAutoShotByWeapon[weapon.Name] or 0
        if (tick() - lastShotTime) < fireRate then return end
        lastAutoShotByWeapon[weapon.Name] = tick()

        performAutoShot(weapon)
    end)
end

do
    RunService.RenderStepped:Connect(function()
        if Settings.SpinbotSpeed > 0 then
            local char = player.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if hrp then
                hrp.CFrame = hrp.CFrame * CFrame.Angles(0, math.rad(Settings.SpinbotSpeed), 0)
            end
        end
    end)

    pcall(function()
        local hook = newcclosure(function() end)
        for _, obj in next, getgc(false) do
            if typeof(obj) == "function" then
                local ok, source = pcall(debug.info, obj, "s")
                if ok and source and source:find("CharacterCollision") then
                    pcall(hookfunction, obj, hook)
                end
            end
        end
    end)

    local noclipConnection = nil

    API.SetNoclipEnabled = function(v)
        Settings.NoclipEnabled = v == true
        if Settings.NoclipEnabled then
            if noclipConnection then return end
            noclipConnection = RunService.Stepped:Connect(function()
                local char = player.Character
                if not char then return end
                for _, part in ipairs(char:GetDescendants()) do
                    if part:IsA("BasePart") and part.CanCollide then part.CanCollide = false end
                end
            end)
        elseif noclipConnection then
            noclipConnection:Disconnect()
            noclipConnection = nil
        end
    end

    UserInputService.JumpRequest:Connect(function()
        if Settings.InfiniteJumpEnabled then
            local char = player.Character
            local humanoid = char and char:FindFirstChildOfClass("Humanoid")
            if humanoid then humanoid:ChangeState(Enum.HumanoidStateType.Jumping) end
        end
    end)

    API.SetInfiniteJumpEnabled = function(v) Settings.InfiniteJumpEnabled = v == true end

    RunService.Heartbeat:Connect(function()
        local char = player.Character
        local antiJump = char and char:FindFirstChild("AntiJump")
        if antiJump then antiJump.Disabled = Settings.InfiniteStamina end
    end)

    API.SetInfiniteStamina = function(v) Settings.InfiniteStamina = v == true end
end

do
    local InvisibleRealCFrame = nil
    local InvisibleAnimationTrack = nil
    local InvisibleRenderKey = "AuraInvisibleRender"
    local InvisibleOriginalTransparency = {}
    local InvisibleOriginalCanCollide = {}

    local function loadInvisibleAnimation(character)
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        if not humanoid then return nil end
        local animator = humanoid:FindFirstChildOfClass("Animator")
        if not animator then return nil end
        local isR15 = humanoid.RigType == Enum.HumanoidRigType.R15
        local animation = Instance.new("Animation")
        animation.AnimationId = isR15 and "rbxassetid://18665825805" or "rbxassetid://215384594"
        local track = animator:LoadAnimation(animation)
        track.Priority = Enum.AnimationPriority.Action4
        track:Play(0, 0.001, 0)
        animation:Destroy()
        task.delay(0, function()
            track.TimePosition = isR15 and 1.95 or 0.4
        end)
        return track
    end

    local function stopInvisible()
        pcall(function() RunService:UnbindFromRenderStep(InvisibleRenderKey) end)
        if InvisibleAnimationTrack then
            InvisibleAnimationTrack:Stop()
            InvisibleAnimationTrack:Destroy()
            InvisibleAnimationTrack = nil
        end
        local character = player.Character
        local rootPart = character and character:FindFirstChild("HumanoidRootPart")
        if rootPart and InvisibleRealCFrame then
            rootPart.CFrame = InvisibleRealCFrame
            local v = rootPart.AssemblyLinearVelocity
            rootPart.AssemblyLinearVelocity = Vector3.new(v.X, 0, v.Z)
        end
        InvisibleRealCFrame = nil

        if character then
            for _, part in ipairs(character:GetDescendants()) do
                if part:IsA("BasePart") and part ~= rootPart then
                    if InvisibleOriginalTransparency[part] ~= nil then
                        part.Transparency = InvisibleOriginalTransparency[part]
                    end
                    if InvisibleOriginalCanCollide[part] ~= nil then
                        part.CanCollide = InvisibleOriginalCanCollide[part]
                    end
                end
            end
            if rootPart then rootPart.Transparency = 1 end
        end
        table.clear(InvisibleOriginalTransparency)
        table.clear(InvisibleOriginalCanCollide)
    end

    local function startInvisible()
        local character = player.Character
        if not character then return end
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        local rootPart = character:FindFirstChild("HumanoidRootPart")
        if not humanoid or not rootPart then return end

        InvisibleAnimationTrack = loadInvisibleAnimation(character)
        InvisibleRealCFrame = nil

        table.clear(InvisibleOriginalTransparency)
        table.clear(InvisibleOriginalCanCollide)
        for _, part in ipairs(character:GetDescendants()) do
            if part:IsA("BasePart") and part ~= rootPart then
                InvisibleOriginalTransparency[part] = part.Transparency
                InvisibleOriginalCanCollide[part] = part.CanCollide
                part.Transparency = 0.5
                part.CanCollide = false
            end
        end
        rootPart.Transparency = 1

        pcall(function() RunService:UnbindFromRenderStep(InvisibleRenderKey) end)

        RunService:BindToRenderStep(InvisibleRenderKey, Enum.RenderPriority.Camera.Value - 1, function()
            if Settings.InvisibleEnabled and InvisibleRealCFrame and rootPart.Parent then
                rootPart.CFrame = InvisibleRealCFrame
                if InvisibleAnimationTrack then InvisibleAnimationTrack:AdjustWeight(0.001) end
            end
        end)
    end

    RunService.Heartbeat:Connect(function()
        if not Settings.InvisibleEnabled then return end
        local character = player.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local rootPart = character and character:FindFirstChild("HumanoidRootPart")
        if not humanoid or not rootPart then return end

        local isR15 = humanoid.RigType == Enum.HumanoidRigType.R15
        local dropOffset = humanoid.HipHeight + (rootPart.Size.Y / 2) - 1
        InvisibleRealCFrame = rootPart.CFrame
        rootPart.CFrame = (rootPart.CFrame - Vector3.new(0, dropOffset, 0)) * CFrame.Angles(math.rad(isR15 and 180 or 90), 0, 0)
        local v = rootPart.AssemblyLinearVelocity
        rootPart.AssemblyLinearVelocity = Vector3.new(v.X, 0, v.Z)
        if InvisibleAnimationTrack then InvisibleAnimationTrack:AdjustWeight(100) end
    end)

    player.CharacterAdded:Connect(function()
        if Settings.InvisibleEnabled then
            task.wait(0.5)
            startInvisible()
        end
    end)

    API.SetInvisibleEnabled = function(v)
        Settings.InvisibleEnabled = v == true
        if Settings.InvisibleEnabled then startInvisible() else stopInvisible() end
    end
end

do
    local AntiInvisibleThreads = {}
    local AntiInvisibleWhitelist = {
        ["http://www.roblox.com/asset/?id=125750702"] = true,
        ["http://www.roblox.com/asset/?id=128777973"] = true,
        ["http://www.roblox.com/asset/?id=128853357"] = true,
        ["http://www.roblox.com/asset/?id=129423030"] = true,
        ["http://www.roblox.com/asset/?id=129423131"] = true,
        ["http://www.roblox.com/asset/?id=129967390"] = true,
        ["http://www.roblox.com/asset/?id=129967478"] = true,
        ["http://www.roblox.com/asset/?id=178130996"] = true,
        ["http://www.roblox.com/asset/?id=180426354"] = true,
        ["http://www.roblox.com/asset/?id=180435571"] = true,
        ["http://www.roblox.com/asset/?id=180435792"] = true,
        ["http://www.roblox.com/asset/?id=180436148"] = true,
        ["http://www.roblox.com/asset/?id=180436334"] = true,
        ["http://www.roblox.com/asset/?id=182393478"] = true,
        ["http://www.roblox.com/asset/?id=182435998"] = true,
        ["http://www.roblox.com/asset/?id=182436842"] = true,
        ["http://www.roblox.com/asset/?id=182436935"] = true,
        ["http://www.roblox.com/asset/?id=182491037"] = true,
        ["http://www.roblox.com/asset/?id=182491065"] = true,
        ["http://www.roblox.com/asset/?id=182491248"] = true,
        ["http://www.roblox.com/asset/?id=182491277"] = true,
        ["http://www.roblox.com/asset/?id=182491368"] = true,
        ["http://www.roblox.com/asset/?id=182491423"] = true,
        ["rbxassetid://279227693"] = true,
        ["rbxassetid://279229192"] = true,
        ["rbxassetid://287112271"] = true,
        ["rbxassetid://388723916"] = true,
        ["rbxassetid://388726667"] = true,
        ["rbxassetid://389472570"] = true,
        ["rbxassetid://405194080"] = true,
        ["rbxassetid://405212265"] = true,
        ["rbxassetid://481088553"] = true,
        ["rbxassetid://481089053"] = true,
        ["rbxassetid://484200742"] = true,
        ["rbxassetid://484926359"] = true,
        ["rbxassetid://83690472549256"] = true,
        ["rbxassetid://107176344504758"] = true,
        ["rbxassetid://111090572475133"] = true,
        ["rbxassetid://113267949064300"] = true,
        ["rbxassetid://131326339350805"] = true,
        ["rbxassetid://18665825805"] = true,
        ["rbxassetid://215384594"] = true,
    }

    pcall(function()
        for _, animation in ipairs(ReplicatedStorage:GetDescendants()) do
            if animation:IsA("Animation") then
                AntiInvisibleWhitelist[animation.AnimationId] = true
            end
        end
    end)

    local function watchAnimationTrack(track)
        local animationId = track.Animation and track.Animation.AnimationId
        if not animationId or AntiInvisibleWhitelist[animationId] then return end
        if AntiInvisibleThreads[track] then task.cancel(AntiInvisibleThreads[track]) end
        AntiInvisibleThreads[track] = task.spawn(function()
            repeat
                track:AdjustWeight(0, 0)
                task.wait()
            until not (track.IsPlaying and Settings.AntiInvisibleEnabled)
            AntiInvisibleThreads[track] = nil
        end)
    end

    local function hookCharacterAnimations(character)
        local humanoid = character:WaitForChild("Humanoid", 5)
        if not humanoid then return end
        local animator = humanoid:WaitForChild("Animator", 5)
        if not animator then return end

        animator.AnimationPlayed:Connect(function(track)
            if Settings.AntiInvisibleEnabled then watchAnimationTrack(track) end
        end)

        for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
            if Settings.AntiInvisibleEnabled then watchAnimationTrack(track) end
        end
    end

    local function hookPlayerAnimations(plr)
        if plr == player then return end
        if plr.Character then task.spawn(hookCharacterAnimations, plr.Character) end
        plr.CharacterAdded:Connect(function(character)
            task.spawn(hookCharacterAnimations, character)
        end)
    end

    for _, plr in ipairs(Players:GetPlayers()) do hookPlayerAnimations(plr) end
    Players.PlayerAdded:Connect(hookPlayerAnimations)

    API.SetAntiInvisibleEnabled = function(v) Settings.AntiInvisibleEnabled = v == true end
end

do
    local MESH_TAG = "HoshinoKorbloxMesh"
    local headBackup = setmetatable({}, { __mode = "k" })
    local legBackup = setmetatable({}, { __mode = "k" })

    local function restoreHeadless(character)
        local backup = character and headBackup[character]
        if not backup then return end
        headBackup[character] = nil
        local head = backup.head
        if head and head.Parent then
            head.Transparency = backup.transparency
            head.CanCollide = backup.canCollide
        end
        for _, entry in ipairs(backup.decals) do
            if entry.decal.Parent then entry.decal.Transparency = entry.transparency end
        end
    end

    local function applyHeadless(character)
        if headBackup[character] then return end
        local head = character:FindFirstChild("Head")
        if not head then return end
        local backup = { head = head, transparency = head.Transparency, canCollide = head.CanCollide, decals = {} }
        headBackup[character] = backup
        for _, child in ipairs(head:GetChildren()) do
            if child:IsA("Decal") then
                backup.decals[#backup.decals + 1] = { decal = child, transparency = child.Transparency }
                child.Transparency = 1
            end
        end
        head.Transparency = 1
        head.CanCollide = false
    end

    local function restoreKorblox(character)
        local backup = character and legBackup[character]
        if not backup then return end
        legBackup[character] = nil
        if backup.leg then
            local mesh = backup.leg:FindFirstChild(MESH_TAG)
            if mesh then mesh:Destroy() end
        end
        for _, entry in ipairs(backup.meshes) do
            if entry.instance and entry.parent and entry.parent.Parent then
                entry.instance.Parent = entry.parent
            end
        end
    end

    local function applyKorblox(character)
        if legBackup[character] then return end
        local rightLeg = character:FindFirstChild("Right Leg")
        if not rightLeg then return end
        local backup = { leg = rightLeg, meshes = {} }
        legBackup[character] = backup
        for _, child in ipairs(rightLeg:GetChildren()) do
            if child:IsA("SpecialMesh") or child:IsA("CharacterMesh") then
                backup.meshes[#backup.meshes + 1] = { instance = child, parent = rightLeg }
                child.Parent = nil
            end
        end
        local mesh = Instance.new("SpecialMesh")
        mesh.Name = MESH_TAG
        mesh.MeshType = Enum.MeshType.FileMesh
        mesh.MeshId = "rbxassetid://101851696"
        mesh.TextureId = "rbxassetid://101851254"
        mesh.Scale = Vector3.one
        mesh.Parent = rightLeg
    end

    API.SetHeadlessEnabled = function(v)
        Settings.HeadlessEnabled = v == true
        local character = player.Character
        if not character then return end
        if Settings.HeadlessEnabled then applyHeadless(character) else restoreHeadless(character) end
    end

    API.SetKorbloxEnabled = function(v)
        Settings.KorbloxEnabled = v == true
        local character = player.Character
        if not character then return end
        if Settings.KorbloxEnabled then applyKorblox(character) else restoreKorblox(character) end
    end

    player.CharacterAdded:Connect(function(character)
        task.wait(1)
        if player.Character ~= character then return end
        if Settings.HeadlessEnabled then applyHeadless(character) end
        if Settings.KorbloxEnabled then applyKorblox(character) end
    end)

    local antiSitConnections = {}

    local function disconnectAntiSit()
        for _, c in ipairs(antiSitConnections) do c:Disconnect() end
        antiSitConnections = {}
    end

    local function hookAntiSit(char)
        disconnectAntiSit()
        if not char then return end
        local humanoid = char:WaitForChild("Humanoid", 5)
        if not humanoid then return end
        table.insert(antiSitConnections, humanoid.Seated:Connect(function(active, seatPart)
            if not Settings.AntiSitEnabled then return end
            if active and seatPart and not seatPart:IsA("VehicleSeat") then
                humanoid.Jump = true
                humanoid.Sit = false
            end
        end))
    end

    task.spawn(hookAntiSit, player.Character)
    player.CharacterAdded:Connect(hookAntiSit)

    API.SetAntiSitEnabled = function(v) Settings.AntiSitEnabled = v == true end

    local antiTaseEnabled = false
    local antiTaseThread = nil

    local function setTaseConnections(disable)
        local remote = API.Remotes.Tased
        if not remote then return end
        local ok, connections = pcall(getconnections, remote.OnClientEvent)
        if not ok then return end
        for _, conn in ipairs(connections) do
            if disable then conn:Disable() else conn:Enable() end
        end
    end

    API.SetAntiTaseEnabled = function(v)
        antiTaseEnabled = v == true
        if antiTaseThread then
            task.cancel(antiTaseThread)
            antiTaseThread = nil
        end
        if antiTaseEnabled then
            antiTaseThread = task.spawn(function()
                while antiTaseEnabled do
                    setTaseConnections(true)
                    task.wait(0.5)
                end
            end)
        else
            setTaseConnections(false)
        end
    end
end

API.WeaponNames = {
    {"M9", "M9 권총"},
    {"Revolver", "리볼버"},
    {"MP5", "MP5 기관단총"},
    {"AK-47", "AK-47 소총"},
    {"M4A1", "M4A1 소총"},
    {"FAL", "FAL 소총"},
    {"Remington 870", "레밍턴 870 산탄총"},
    {"M700", "M700 저격총"},
}

do
    local function isGunName(name)
        for _, e in ipairs(API.WeaponNames) do
            if e[1] == name then return true end
        end
        return false
    end

    local gunSwitchThread = nil
    local cycleAllWeaponList = {}
    local cycleAllConnections = {}

    local function refreshCycleAllList()
        local newList = {}
        local backpack = player:FindFirstChild("Backpack")
        if backpack then
            for _, tool in ipairs(backpack:GetChildren()) do
                if tool:IsA("Tool") and isGunName(tool.Name) then table.insert(newList, tool.Name) end
            end
        end
        local char = player.Character
        local equipped = char and char:FindFirstChildOfClass("Tool")
        if equipped and isGunName(equipped.Name) and not table.find(newList, equipped.Name) then
            table.insert(newList, equipped.Name)
        end
        cycleAllWeaponList = newList
    end

    local function hookCycleAllContainers(char)
        for _, c in ipairs(cycleAllConnections) do c:Disconnect() end
        cycleAllConnections = {}

        local function watch(container)
            if not container then return end
            table.insert(cycleAllConnections, container.ChildAdded:Connect(function(child)
                if child:IsA("Tool") then refreshCycleAllList() end
            end))
            table.insert(cycleAllConnections, container.ChildRemoved:Connect(function(child)
                if child:IsA("Tool") then refreshCycleAllList() end
            end))
        end
        watch(player:FindFirstChild("Backpack"))
        watch(char)
        refreshCycleAllList()
    end

    hookCycleAllContainers(player.Character)
    player.CharacterAdded:Connect(function(char)
        task.wait(0.1)
        hookCycleAllContainers(char)
    end)

    local function startGunSwitch()
        if gunSwitchThread then
            pcall(task.cancel, gunSwitchThread)
            gunSwitchThread = nil
        end

        gunSwitchThread = task.spawn(function()
            while Settings.GunSwitchEnabled do
                local char = player.Character
                local humanoid = char and char:FindFirstChildOfClass("Humanoid")
                if not humanoid or humanoid.Health <= 0 then
                    task.wait()
                    continue
                end

                local weaponList = Settings.GunSwitchCycleAll and cycleAllWeaponList or Settings.GunSwitchList
                if #weaponList == 0 then
                    task.wait()
                    continue
                end

                for _, weaponName in ipairs(weaponList) do
                    if not Settings.GunSwitchEnabled then break end
                    local weapon = player.Backpack:FindFirstChild(weaponName)
                    if weapon then pcall(function() humanoid:EquipTool(weapon) end) end
                    task.wait(Settings.GunSwitchDelay)
                end
            end
        end)
    end

    API.ToggleGunSwitch = function(enabled)
        Settings.GunSwitchEnabled = enabled == true
        if Settings.GunSwitchEnabled then
            startGunSwitch()
        else
            if gunSwitchThread then
                pcall(task.cancel, gunSwitchThread)
                gunSwitchThread = nil
            end
            local char = player.Character
            local humanoid = char and char:FindFirstChildOfClass("Humanoid")
            if humanoid then humanoid:UnequipTools() end
        end
    end

    player.CharacterAdded:Connect(function()
        if Settings.GunSwitchEnabled then
            task.wait(0.1)
            startGunSwitch()
        end
    end)

    local ToolPropertiesFolder = nil
    task.spawn(function()
        local sharedModules = ReplicatedStorage:WaitForChild("SharedModules", 10)
        ToolPropertiesFolder = sharedModules and sharedModules:WaitForChild("ToolProperties", 5)
    end)

    local function applyGunMod(tool)
        if not tool or not tool:IsA("Tool") then return end
        if not isGunName(tool.Name) then return end
        if not Settings.GunModEnabled then return end

        tool:SetAttribute("AutoFire", Settings.AutoFire == true)

        if Settings.FastFirerateEnabled then
            local rate = Settings.FireRateValue or 0.01
            tool:SetAttribute("FireRate", rate)

            if ToolPropertiesFolder then
                pcall(function()
                    local moduleScript = ToolPropertiesFolder:FindFirstChild(tool.Name)
                    if moduleScript then
                        local props = require(moduleScript)
                        props.FireRate = rate
                        props.AutoFire = Settings.AutoFire == true
                    end
                end)
            end
        end
    end

    local function forEachTool(fn)
        local char = player.Character
        if char then
            for _, tool in ipairs(char:GetChildren()) do fn(tool) end
        end
        local backpack = player:FindFirstChild("Backpack")
        if backpack then
            for _, tool in ipairs(backpack:GetChildren()) do fn(tool) end
        end
    end

    local function hookContainer(container, fn, delay)
        if not container then return end
        container.ChildAdded:Connect(function(child)
            task.wait(delay)
            fn(child)
        end)
    end

    local function applyGunModToAllTools() forEachTool(applyGunMod) end

    hookContainer(player:FindFirstChild("Backpack"), applyGunMod, 0.05)
    hookContainer(player.Character, applyGunMod, 0.05)
    player.CharacterAdded:Connect(function(char)
        hookContainer(char, applyGunMod, 0.05)
        task.wait(0.3)
        applyGunModToAllTools()
    end)

    API.SetGunModEnabled = function(v)
        Settings.GunModEnabled = v == true
        applyGunModToAllTools()
    end
    API.SetGunModAutoFire = function(v)
        Settings.AutoFire = v == true
        applyGunModToAllTools()
    end
    API.SetGunModFastFirerate = function(v)
        Settings.FastFirerateEnabled = v == true
        applyGunModToAllTools()
    end
    API.SetGunModFireRate = function(v)
        Settings.FireRateValue = v
        if Settings.FastFirerateEnabled then applyGunModToAllTools() end
    end

    local autoReloadInProgress = {}

    local function performAutoReload(weapon)
        local reloadRemote = API.Remotes.Reload
        if not weapon or not reloadRemote then return end
        if autoReloadInProgress[weapon] then return end
        if (weapon:GetAttribute("Local_ReloadSession") or 0) ~= 0 then return end

        local behavior = weapon:GetAttribute("Behavior")
        local storedAmmo = weapon:GetAttribute("StoredAmmo")
        if behavior == "Sniper" and storedAmmo and storedAmmo <= 0 then return end

        autoReloadInProgress[weapon] = true

        local reloadTime = weapon:GetAttribute("ReloadTime") or 1
        local session = tick()
        weapon:SetAttribute("Local_ReloadSession", session)

        task.spawn(function() reloadRemote:InvokeServer() end)

        task.delay(reloadTime, function()
            if weapon:GetAttribute("Local_ReloadSession") == session then
                if behavior == "Sniper" then
                    local currentAmmo = weapon:GetAttribute("Local_CurrentAmmo") or 0
                    local maxAmmo = weapon:GetAttribute("MaxAmmo") or 1
                    if currentAmmo < maxAmmo then
                        weapon:SetAttribute("Local_CurrentAmmo", 1)
                        API.updateAmmoLabel(weapon, 1)
                    end
                else
                    local maxAmmo = weapon:GetAttribute("MaxAmmo") or 0
                    weapon:SetAttribute("Local_CurrentAmmo", maxAmmo)
                    API.updateAmmoLabel(weapon, maxAmmo)
                end
                weapon:SetAttribute("Local_ReloadSession", 0)
            end
            autoReloadInProgress[weapon] = nil
        end)
    end

    RunService.Heartbeat:Connect(function()
        if not Settings.AutoReloadEnabled then return end
        local weapon = API.getEquippedWeapon()
        if not weapon or not isGunName(weapon.Name) then return end
        local currentAmmo = weapon:GetAttribute("Local_CurrentAmmo") or 0
        local reloadSession = weapon:GetAttribute("Local_ReloadSession") or 0
        if currentAmmo > 0 or reloadSession ~= 0 then return end
        performAutoReload(weapon)
    end)

    API.SetAutoReloadEnabled = function(v) Settings.AutoReloadEnabled = v == true end

    local SkinSettings = {
        Enabled = false,
        Color = Color3.fromRGB(255, 255, 255),
        Transparency = 0,
        Material = Enum.Material.SmoothPlastic,
        TextureEnabled = false,
        TextureId = "",
    }

    local originalPartProps = {}
    local excludedPartNames = {"Handle", "Muzzle"}

    local materialMap = {
        ForceField = Enum.Material.ForceField,
        SmoothPlastic = Enum.Material.SmoothPlastic,
        DiamondPlate = Enum.Material.DiamondPlate,
        Metal = Enum.Material.Metal,
        Marble = Enum.Material.Marble,
        Neon = Enum.Material.Neon,
    }

    local TextureMap = {
        Matrix = "rbxassetid://108962544192848",
        BlueVoid = "rbxassetid://127882926538331",
        ClassicBlueWhite = "rbxassetid://80810460581216",
        GreenBlack = "rbxassetid://124882447520456",
        White = "rbxassetid://121082905685777",
        BlueSkyWhiteGuns = "rbxassetid://84745365197133",
        Water = "rbxassetid://119639132290940",
        Aurora = "rbxassetid://124100490232201",
        EpicWhite = "rbxassetid://100880863815885",
        PinkWhite = "rbxassetid://95856803518597",
        BlueStars = "rbxassetid://118405531972534",
    }

    local function storeOriginalProps(tool)
        for _, part in ipairs(tool:GetDescendants()) do
            if part:IsA("BasePart") and not table.find(excludedPartNames, part.Name) and not originalPartProps[part] then
                originalPartProps[part] = {
                    Color = part.Color,
                    Material = part.Material,
                    Transparency = part.Transparency,
                    TextureID = part:IsA("MeshPart") and part.TextureID or nil,
                }
            end
        end
    end

    local function applyWeaponSkin(tool)
        if not tool or not tool:IsA("Tool") then return end
        if not isGunName(tool.Name) then return end

        storeOriginalProps(tool)

        for _, part in ipairs(tool:GetDescendants()) do
            if part:IsA("BasePart") and not table.find(excludedPartNames, part.Name) then
                local orig = originalPartProps[part]
                if SkinSettings.Enabled then
                    part.Color = SkinSettings.Color
                    part.Material = SkinSettings.Material
                    part.Transparency = SkinSettings.Transparency
                elseif orig then
                    part.Color = orig.Color
                    part.Material = orig.Material
                    part.Transparency = orig.Transparency
                end

                if part:IsA("MeshPart") then
                    if SkinSettings.TextureEnabled and SkinSettings.TextureId ~= "" then
                        part.TextureID = SkinSettings.TextureId
                    elseif orig and orig.TextureID then
                        part.TextureID = orig.TextureID
                    end
                end
            end
        end
    end

    local function applyWeaponSkinToAllTools() forEachTool(applyWeaponSkin) end

    hookContainer(player:FindFirstChild("Backpack"), applyWeaponSkin, 0.05)
    hookContainer(player.Character, applyWeaponSkin, 0.05)
    player.CharacterAdded:Connect(function(char)
        hookContainer(char, applyWeaponSkin, 0.05)
        task.wait(0.3)
        applyWeaponSkinToAllTools()
    end)

    API.SetWeaponColorEnabled = function(v)
        SkinSettings.Enabled = v == true
        applyWeaponSkinToAllTools()
    end
    API.SetWeaponColorRGB = function(v)
        SkinSettings.Color = v
        if SkinSettings.Enabled then applyWeaponSkinToAllTools() end
    end
    API.SetWeaponTransparency = function(v)
        SkinSettings.Transparency = v
        if SkinSettings.Enabled then applyWeaponSkinToAllTools() end
    end
    API.SetWeaponMaterial = function(v)
        SkinSettings.Material = materialMap[v] or Enum.Material.SmoothPlastic
        if SkinSettings.Enabled then applyWeaponSkinToAllTools() end
    end
    API.SetWeaponTextureEnabled = function(v)
        SkinSettings.TextureEnabled = v == true
        applyWeaponSkinToAllTools()
    end
    API.SetWeaponTexture = function(v)
        SkinSettings.TextureId = TextureMap[v] or ""
        if SkinSettings.TextureEnabled then applyWeaponSkinToAllTools() end
    end

    local SoundPacks = {
        SilencedShot = 9341262362,
        BubbleShot = 109244508089412,
        LaserShot = 109075387966089,
        DartGun = 5924183835,
        EnergyShot = 113363294416214,
        Neverlose = 82938206376993,
    }
    local CurrentSoundPack = nil

    local function applySoundPackToTool(tool)
        if not tool or not tool:IsA("Tool") then return end
        if not isGunName(tool.Name) then return end
        local handle = tool:FindFirstChild("Handle")
        local shootSound = handle and handle:FindFirstChild("ShootSound")
        local id = CurrentSoundPack and SoundPacks[CurrentSoundPack]
        if shootSound and id then shootSound.SoundId = "rbxassetid://" .. id end
    end

    local function applySoundPackToAllTools() forEachTool(applySoundPackToTool) end

    local function soundHook(child)
        if child:IsA("Tool") then applySoundPackToTool(child) end
    end
    hookContainer(player:FindFirstChild("Backpack"), soundHook, 0)
    hookContainer(player.Character, soundHook, 0)
    player.CharacterAdded:Connect(function(char)
        hookContainer(char, soundHook, 0)
        task.wait(0.5)
        applySoundPackToAllTools()
    end)

    API.SetWeaponSoundPack = function(v)
        if v == "None" or not v then CurrentSoundPack = nil else CurrentSoundPack = v end
        applySoundPackToAllTools()
    end

    local CustomBulletColorEnabled = false
    local CustomBulletColor = Color3.fromRGB(255, 255, 0)

    API.SetCustomBulletColorEnabled = function(v) CustomBulletColorEnabled = v == true end
    API.SetBulletColorRGB = function(c) CustomBulletColor = c end

    local TaserFadeTween = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
    local SniperFadeTween = TweenInfo.new(2.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

    task.spawn(function()
        local sharedModules = ReplicatedStorage:WaitForChild("SharedModules", 10)
        local tracersModule = sharedModules and sharedModules:WaitForChild("GunTracers", 5)
        if not tracersModule then return end
        local ok, GunTracers = pcall(require, tracersModule)
        if not ok then return end

        local function makeRay(p1, p2, thickness)
            local dist = (p1 - p2).Magnitude
            local part = Instance.new("Part")
            part.Name = "RayPart"
            part.Material = Enum.Material.Neon
            part.Anchored = true
            part.Transparency = 0.5
            part.formFactor = Enum.FormFactor.Custom
            part.Size = Vector3.new(thickness, thickness, dist)
            part.CFrame = CFrame.new((p1 + p2) / 2, p2)
            part.CanCollide = false
            part.CanQuery = false
            part.CanTouch = false
            return part
        end

        function GunTracers.createTaser(p8, p9)
            local part = makeRay(p8, p9, 0.2)
            if CustomBulletColorEnabled then
                part.Color = CustomBulletColor
            else
                part.BrickColor = BrickColor.new("Cyan")
            end
            Debris:AddItem(part, 2)

            local light = Instance.new("SurfaceLight", part)
            light.Color = CustomBulletColorEnabled and CustomBulletColor or Color3.fromRGB(0, 234, 255)
            light.Range = 7
            light.Face = Enum.NormalId.Bottom
            light.Brightness = 5
            light.Angle = 180

            TweenService:Create(part, TaserFadeTween, { Transparency = 1 }):Play()
            TweenService:Create(light, TaserFadeTween, { Brightness = 0 }):Play()
            part.Parent = workspace.CurrentCamera
        end

        function GunTracers.createSniper(p16, p17)
            local part = makeRay(p16, p17, 0.17)
            if CustomBulletColorEnabled then
                part.Color = CustomBulletColor
            else
                part.BrickColor = BrickColor.new("Medium stone grey")
            end
            Debris:AddItem(part, 4)
            TweenService:Create(part, SniperFadeTween, { Transparency = 1 }):Play()
            part.Parent = workspace.CurrentCamera
        end

        function GunTracers.createBullet(p21, p22)
            local part = makeRay(p21, p22, 0.1)
            if CustomBulletColorEnabled then
                part.Color = CustomBulletColor
            else
                part.BrickColor = BrickColor.Yellow()
            end
            Debris:AddItem(part, 0.05)
            part.Parent = workspace.CurrentCamera
        end
    end)
end

do
    local hitboxModified = {}

    local function resetHitbox(hrp)
        if not hrp or not hrp.Parent then return end
        hrp.Size = Vector3.new(2, 2, 1)
        hrp.Transparency = 1
        hrp.CanCollide = false
        hrp.Material = Enum.Material.Plastic
        hrp.Shape = Enum.PartType.Block
    end

    local function applyHitbox(plr)
        if plr == player then return end
        local char = plr.Character
        if not char then return end
        local hrp = char:FindFirstChild("HumanoidRootPart")
        if not hrp then return end

        local humanoid = char:FindFirstChildOfClass("Humanoid")
        local isSeated = humanoid and (humanoid.Sit or humanoid.SeatPart ~= nil)

        if isSeated or (Settings.HitboxTeamCheck and player.Team and plr.Team == player.Team) then
            if hitboxModified[hrp] then
                resetHitbox(hrp)
                hitboxModified[hrp] = nil
            end
            return
        end

        local size = Settings.HitboxSize
        hrp.Size = Vector3.new(size, size, size)
        hrp.Transparency = Settings.HitboxTransparency
        hrp.CanCollide = false
        hrp.Material = Enum.Material.ForceField
        hrp.Shape = (Settings.HitboxShape == "Ball") and Enum.PartType.Ball or Enum.PartType.Block

        hitboxModified[hrp] = true
    end

    RunService.Heartbeat:Connect(function()
        if not Settings.HitboxExpanderEnabled then
            for hrp in pairs(hitboxModified) do resetHitbox(hrp) end
            table.clear(hitboxModified)
            return
        end
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= player and plr.Character then applyHitbox(plr) end
        end
    end)

    Players.PlayerRemoving:Connect(function(plr)
        local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
        if hrp then hitboxModified[hrp] = nil end
    end)

    local gettingWeapon = false
    local OriginalGetWeaponsPosition = nil

    local function getWeapon(toolName, label)
        if gettingWeapon then return end
        gettingWeapon = true

        local char = player.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")

        if not (char and root) or char:FindFirstChild("ForceField")
            or player.Backpack:FindFirstChild(toolName) or char:FindFirstChild(toolName) then
            gettingWeapon = false
            return
        end

        local giver
        for _, v in ipairs(workspace:GetDescendants()) do
            if v.Name == "TouchGiver" and v:GetAttribute("ToolName") == toolName then
                giver = v:FindFirstChildWhichIsA("BasePart")
                break
            end
        end

        if not giver then
            gettingWeapon = false
            return
        end

        notify("무기 획득", label .. " 획득을 시도하는 중...", "Info")

        local originalGiverCFrame = giver.CFrame
        local undergroundCFrame = originalGiverCFrame - Vector3.new(0, 15.5, 0)

        giver.CanTouch = true
        giver.CFrame = undergroundCFrame
        root.Anchored = true
        char:PivotTo(undergroundCFrame + Vector3.new(0, 5, 0))

        task.wait(0.25)
        firetouchinterest(giver, root, 0)
        task.wait(0.3)
        firetouchinterest(giver, root, 1)

        if giver and giver.Parent then giver.CFrame = originalGiverCFrame end

        local function hasWeapon()
            char = player.Character
            return player.Backpack:FindFirstChild(toolName) ~= nil or (char and char:FindFirstChild(toolName) ~= nil)
        end

        local obtained = false
        local elapsed = 0
        while elapsed < 5.5 do
            if hasWeapon() then
                obtained = true
                break
            end
            task.wait(0.1)
            elapsed = elapsed + 0.1
        end

        if obtained then
            notify("무기 획득", label .. " 획득에 성공했습니다!", "Success")
        else
            notify("무기 획득", label .. " 획득에 실패했습니다.", "Error")
        end

        root.Anchored = false
        gettingWeapon = false
    end

    API.GetWeapons = function()
        task.spawn(function()
            local char = player.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if root then OriginalGetWeaponsPosition = root.CFrame end

            for _, toolName in ipairs(Settings.GetWeaponsList) do
                local label = toolName
                for _, e in ipairs(API.WeaponNames) do
                    if e[1] == toolName then label = e[2] end
                end
                getWeapon(toolName, label)
            end

            char = player.Character
            if char and OriginalGetWeaponsPosition then char:PivotTo(OriginalGetWeaponsPosition) end
        end)
    end

    player.CharacterAdded:Connect(function(character)
        if not Settings.AutoGetWeapons then return end
        task.spawn(function()
            character:WaitForChild("HumanoidRootPart", 5)
            local startTime = tick()
            while character:FindFirstChild("ForceField") and tick() - startTime < 10 do
                task.wait(0.25)
            end
            task.wait(0.5)
            if player.Character == character then API.GetWeapons() end
        end)
    end)
end

do
    local carContainer = workspace:WaitForChild("CarContainer", 10)
    local listcars = {}
    local carNameLookup = {}
    local currentCar = nil
    local seatConnection = nil

    local function refreshCarList()
        listcars = {}
        carNameLookup = {}
        if not carContainer then return end
        for _, car in ipairs(carContainer:GetChildren()) do
            local seat = car:FindFirstChild("VehicleSeat", true)
            if seat and car:FindFirstChild("Wheels") and not seat.Occupant then
                table.insert(listcars, car.Name)
                carNameLookup[car.Name] = car
            end
        end
    end

    local function getCarFromSeat(seat)
        if not carContainer then return nil end
        local model = seat
        local iterations = 0
        while model and model.Parent and model.Parent ~= carContainer do
            model = model.Parent
            iterations += 1
            if iterations > 20 then return nil end
        end
        if model and model.Parent == carContainer then return model end
        return nil
    end

    local function hookCharacterSeat(char)
        task.spawn(function()
            local humanoid = char:WaitForChild("Humanoid", 5)
            if not humanoid or not char.Parent then return end
            if seatConnection then
                seatConnection:Disconnect()
                seatConnection = nil
            end
            currentCar = nil
            seatConnection = humanoid.Seated:Connect(function(_, seatPart)
                if seatPart and seatPart:IsA("VehicleSeat") then
                    currentCar = getCarFromSeat(seatPart)
                else
                    currentCar = nil
                end
            end)
        end)
    end

    if player.Character then hookCharacterSeat(player.Character) end
    player.CharacterAdded:Connect(hookCharacterSeat)

    local function flipCarVertical()
        local car = currentCar
        if not car then return end
        local main = car:FindFirstChild("Body") and car.Body:FindFirstChild("Main")
        if not main then return end
        car.PrimaryPart = main
        local curCF = main.CFrame
        local x, y, z = curCF:ToEulerAnglesYXZ()
        car:PivotTo(CFrame.new(curCF.Position) * CFrame.Angles(x + math.pi, y, z))
    end

    local function teleportCarToMe(carName)
        local car = carNameLookup[carName]
        if not car or not car:IsA("Model") then return false end

        local character = player.Character
        local humanoidRootPart = character and character:FindFirstChild("HumanoidRootPart")
        if not humanoidRootPart then return false end

        local body = car:FindFirstChild("Body")
        local main = body and body:FindFirstChild("Main")
        if not main then return false end

        local vehicleSeat = car:FindFirstChild("VehicleSeat", true)
        if not vehicleSeat then return false end

        local targetPos = humanoidRootPart.Position + Vector3.new(0, 3, 0)
        local curCF = main.CFrame
        local x, y, z = curCF:ToEulerAnglesYXZ()
        local targetCFrame = CFrame.new(targetPos) * CFrame.Angles(x, y, z)

        local partData = {}
        for _, v in ipairs(car:GetDescendants()) do
            if v:IsA("BasePart") then
                table.insert(partData, { part = v, wasAnchored = v.Anchored, wasCanCollide = v.CanCollide })
                v.Anchored = true
                v.CanCollide = false
            end
        end

        car.PrimaryPart = main

        local characterParts = {}
        for _, v in ipairs(character:GetDescendants()) do
            if v:IsA("BasePart") then
                table.insert(characterParts, { part = v, wasCanCollide = v.CanCollide })
                v.CanCollide = false
            end
        end

        local success = false
        for attempt = 1, 20 do
            pcall(function() car:PivotTo(targetCFrame) end)
            task.wait()
            if (main.Position - targetPos).Magnitude < 5 then
                success = true
                break
            end
            if attempt % 5 == 0 then
                targetCFrame = CFrame.new(targetPos + Vector3.new(math.random(-2, 2), 0, math.random(-2, 2))) * CFrame.Angles(x, y, z)
            end
        end

        task.spawn(function()
            for _ = 1, 20 do
                if not character or not character:FindFirstChild("HumanoidRootPart") then break end
                pcall(function() character:PivotTo(vehicleSeat.CFrame + Vector3.new(0, 1, 0)) end)
                task.wait()
                local hrp = character:FindFirstChild("HumanoidRootPart")
                if hrp and (hrp.Position - vehicleSeat.Position).Magnitude < 3 then break end
            end
        end)

        task.wait(0.2)

        local restoreConnection
        restoreConnection = RunService.RenderStepped:Connect(function()
            restoreConnection:Disconnect()
            for _, data in ipairs(characterParts) do
                if data.part and data.part.Parent then data.part.CanCollide = data.wasCanCollide end
            end
            for _, data in ipairs(partData) do
                if data.part and data.part.Parent then
                    data.part.Anchored = data.wasAnchored
                    data.part.CanCollide = data.wasCanCollide
                end
            end
        end)

        return success
    end

    API.FlipVehicle = flipCarVertical
    API.RefreshCarList = function()
        refreshCarList()
        return listcars
    end
    API.BringCar = function(carName)
        if carName then task.spawn(teleportCarToMe, carName) end
    end
    API.TeleportToCar = function(carName)
        local car = carNameLookup[carName]
        if car then
            local seat = car:FindFirstChild("VehicleSeat", true)
            if seat and player.Character then player.Character:MoveTo(seat.Position) end
        end
    end

    task.spawn(function()
        local MOVE_STEP = 1
        local TOL = 0.1
        local baseY, targetY, lastSlider = nil, nil, nil

        local function removeCarPart()
            local p = workspace:FindFirstChild("CarPart")
            if p then p:Destroy() end
        end

        while true do
            task.wait()
            if not Settings.VehicleFlyEnabled then
                baseY, targetY, lastSlider = nil, nil, nil
                removeCarPart()
                continue
            end

            local car = currentCar
            if not car then
                removeCarPart()
                baseY, targetY, lastSlider = nil, nil, nil
                continue
            end

            local main = car:FindFirstChild("Body") and car.Body:FindFirstChild("Main")
            if not main then continue end
            car.PrimaryPart = main
            local curCF = main.CFrame
            local curPos = curCF.Position
            local sliderVal = Settings.VehicleFlyHeight

            if not workspace:FindFirstChild("CarPart") then
                local p = Instance.new("Part")
                p.Size = Vector3.new(100, 1, 100)
                p.Name = "CarPart"
                p.Anchored = true
                p.CanCollide = true
                p.Material = Enum.Material.SmoothPlastic
                p.Color = Color3.fromRGB(100, 100, 100)
                p.Transparency = 1
                p.Parent = workspace
            end

            if not baseY then
                baseY = curPos.Y
                targetY = baseY + sliderVal
                lastSlider = sliderVal
            elseif sliderVal ~= lastSlider then
                targetY = baseY + sliderVal
                lastSlider = sliderVal
            end

            if curPos.Y < targetY - TOL then
                local x, y, z = curCF:ToEulerAnglesYXZ()
                car:PivotTo(CFrame.new(Vector3.new(curPos.X, math.min(curPos.Y + MOVE_STEP, targetY), curPos.Z)) * CFrame.Angles(x, y, z))
            elseif curPos.Y > targetY + TOL then
                local x, y, z = curCF:ToEulerAnglesYXZ()
                car:PivotTo(CFrame.new(Vector3.new(curPos.X, math.max(curPos.Y - MOVE_STEP, targetY), curPos.Z)) * CFrame.Angles(x, y, z))
            end
        end
    end)

    RunService.Heartbeat:Connect(function()
        pcall(function()
            local carPart = workspace:FindFirstChild("CarPart")
            if not carPart then return end
            local car = currentCar
            if not car or not car:FindFirstChild("Wheels") then return end
            local wheel = car.Wheels:FindFirstChildWhichIsA("BasePart")
            if not wheel then return end
            carPart.Position = Vector3.new(wheel.Position.X, wheel.Position.Y - 1.3, wheel.Position.Z)
        end)
    end)

    local VehicleTorqueDefault = 5
    local VehicleTurnSpeedDefault = 5
    local vehicleSpeedApplied = false

    RunService.RenderStepped:Connect(function()
        local car = currentCar
        if not car then return end
        local rwd = car:FindFirstChild("RWD")
        local lw = car:FindFirstChild("LW") and car.LW:FindFirstChild("VS")
        local rw = car:FindFirstChild("RW") and car.RW:FindFirstChild("VS")
        local vehicleseat = car:FindFirstChild("Body") and car.Body:FindFirstChild("VehicleSeat")
        if not (rwd and lw and rw and vehicleseat) then return end

        if Settings.VehicleMaxSpeedEnabled then
            vehicleSpeedApplied = true
            for _, obj in ipairs({ rwd, lw, rw, vehicleseat }) do
                obj.MaxSpeed = Settings.VehicleMaxSpeed
                obj.Torque = VehicleTorqueDefault
                obj.TurnSpeed = VehicleTurnSpeedDefault
            end
        elseif vehicleSpeedApplied then
            vehicleSpeedApplied = false
            for _, obj in ipairs({ rwd, lw, rw, vehicleseat }) do obj.TurnSpeed = 1 end
        end
    end)
end

do
    local KillEffectGui = Instance.new("ScreenGui")
    KillEffectGui.Name = "KillEffectGui"
    KillEffectGui.ResetOnSpawn = false
    KillEffectGui.IgnoreGuiInset = true
    KillEffectGui.DisplayOrder = 999
    KillEffectGui.Parent = playerGui

    local KillEffectFrame = Instance.new("Frame")
    KillEffectFrame.Name = "KillEffectFrame"
    KillEffectFrame.AnchorPoint = Vector2.new(0.5, 0.5)
    KillEffectFrame.Position = UDim2.fromScale(0.5, 0.5)
    KillEffectFrame.Size = UDim2.fromScale(1, 1)
    KillEffectFrame.BackgroundColor3 = Settings.KillEffectColor
    KillEffectFrame.BackgroundTransparency = 1
    KillEffectFrame.BorderSizePixel = 0
    KillEffectFrame.ZIndex = 999
    KillEffectFrame.Parent = KillEffectGui

    local killEffectPlaying = false

    local function playKillEffect()
        if not Settings.KillEffectEnabled or killEffectPlaying then return end
        killEffectPlaying = true

        KillEffectFrame.BackgroundColor3 = Settings.KillEffectColor
        KillEffectFrame.BackgroundTransparency = 1

        local fadeDuration = Settings.KillEffectFadeDuration

        local fadeIn = TweenService:Create(KillEffectFrame,
            TweenInfo.new(fadeDuration / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
            { BackgroundTransparency = 0.4 })
        local fadeOut = TweenService:Create(KillEffectFrame,
            TweenInfo.new(fadeDuration / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.In),
            { BackgroundTransparency = 1 })

        fadeIn:Play()
        fadeIn.Completed:Wait()
        fadeOut:Play()
        fadeOut.Completed:Wait()

        killEffectPlaying = false
    end

    local function onKillFeedEntry(entry)
        if not entry:IsA("IntValue") then return end

        local killerDisplay, killerUser, victimDisplay, weapon =
            entry.Name:match("^(.-)%s*%(@(.-)%)%s*killed%s+(.-)%s+with%s+(.+)$")
        if not killerDisplay then return end

        if Settings.KillLogsEnabled then
            local weaponLabel = weapon
            for _, e in ipairs(API.WeaponNames) do
                if e[1] == weapon then
                    weaponLabel = e[2]
                    break
                end
            end
            notify("킬 로그", killerDisplay .. " 님이 " .. victimDisplay .. " 님을 " .. weaponLabel .. "(으)로 처치했습니다", "Info")
        end

        if killerUser == player.Name then
            task.spawn(playKillEffect)
            API.playKillSound()
        end
    end

    task.spawn(function()
        local folder = ReplicatedStorage:WaitForChild("Killfeed", 10)
        if folder then folder.ChildAdded:Connect(onKillFeedEntry) end
    end)

    API.SetKillEffectColor = function(c) Settings.KillEffectColor = c end
end

do
    local skyboxes = {
        GraySkybox = { SkyboxBk = "rbxassetid://154987705", SkyboxDn = "rbxassetid://154987705", SkyboxFt = "rbxassetid://154987705", SkyboxLf = "rbxassetid://154987705", SkyboxRt = "rbxassetid://154987705", SkyboxUp = "rbxassetid://154987705" },
        Donk666 = { SkyboxBk = "rbxassetid://121222457209872", SkyboxDn = "rbxassetid://121222457209872", SkyboxFt = "rbxassetid://121222457209872", SkyboxLf = "rbxassetid://121222457209872", SkyboxRt = "rbxassetid://121222457209872", SkyboxUp = "rbxassetid://121222457209872" },
        Snow = { SkyboxBk = "rbxassetid://155657655", SkyboxDn = "rbxassetid://155674246", SkyboxFt = "rbxassetid://155657609", SkyboxLf = "rbxassetid://155657671", SkyboxRt = "rbxassetid://155657619", SkyboxUp = "rbxassetid://155674931" },
        Cartoon = { SkyboxBk = "rbxassetid://15114954171", SkyboxDn = "rbxassetid://15114958869", SkyboxFt = "rbxassetid://15114963740", SkyboxLf = "rbxassetid://15114957947", SkyboxRt = "rbxassetid://15114955238", SkyboxUp = "rbxassetid://15114948718" },
        Lince = { SkyboxBk = "rbxassetid://102112718813044", SkyboxDn = "rbxassetid://102112718813044", SkyboxFt = "rbxassetid://102112718813044", SkyboxLf = "rbxassetid://102112718813044", SkyboxRt = "rbxassetid://102112718813044", SkyboxUp = "rbxassetid://102112718813044" },
        Red = { SkyboxBk = "rbxassetid://401664839", SkyboxDn = "rbxassetid://401664862", SkyboxFt = "rbxassetid://401664960", SkyboxLf = "rbxassetid://401664881", SkyboxRt = "rbxassetid://401664901", SkyboxUp = "rbxassetid://401664936" },
        Slam = { SkyboxBk = "rbxassetid://111576755001670", SkyboxDn = "rbxassetid://111576755001670", SkyboxFt = "rbxassetid://111576755001670", SkyboxLf = "rbxassetid://111576755001670", SkyboxRt = "rbxassetid://111576755001670", SkyboxUp = "rbxassetid://111576755001670" },
        GreenEyeball = { SkyboxBk = "rbxassetid://113857258921684", SkyboxDn = "rbxassetid://131099902234134", SkyboxFt = "rbxassetid://98342317659302", SkyboxLf = "rbxassetid://130914716725043", SkyboxRt = "rbxassetid://93970360759256", SkyboxUp = "rbxassetid://135000456639127" },
        Morioh = { SkyboxBk = "rbxassetid://414118015", SkyboxDn = "rbxassetid://414117901", SkyboxFt = "rbxassetid://414117817", SkyboxLf = "rbxassetid://414118150", SkyboxRt = "rbxassetid://414118255", SkyboxUp = "rbxassetid://414118438" },
        Rainy = { SkyboxBk = "rbxassetid://4498828382", SkyboxDn = "rbxassetid://4498828812", SkyboxFt = "rbxassetid://4498829917", SkyboxLf = "rbxassetid://4498830911", SkyboxRt = "rbxassetid://4498830417", SkyboxUp = "rbxassetid://4498831746" },
        Rusk1ddski = { SkyboxBk = "rbxassetid://139878758241374", SkyboxDn = "rbxassetid://139878758241374", SkyboxFt = "rbxassetid://139878758241374", SkyboxLf = "rbxassetid://139878758241374", SkyboxRt = "rbxassetid://139878758241374", SkyboxUp = "rbxassetid://139878758241374" },
    }

    local currentSky = nil

    API.SetSkybox = function(key)
        if currentSky then
            currentSky:Destroy()
            currentSky = nil
        end
        local data = skyboxes[key]
        if not data then return end
        local sky = Instance.new("Sky")
        sky.Name = "AuraSky"
        for prop, value in pairs(data) do sky[prop] = value end
        sky.Parent = Lighting
        currentSky = sky
    end

    API.SetFogColor = function(c) Lighting.FogColor = c end
end

do
    local state = { cleanup = nil, objects = nil, shown = nil }

    local function build(objects)
        local Config = {
            CenterOffset = Vector2.new(0, 0),
            LightAngle = -math.pi * 0.75,
            RingSides = 160,
            BlobsA = 8,
            BlobsB = 6,
            BlobSteps = 5,
            BlobAlphaA = 0.026,
            BlobAlphaB = 0.022,
            SpinHzA = 0.07,
            SpinHzB = -0.05,
            HueHz = 0.03,
            Saturation = 0.55,
            TintTransparency = 0.03,
            BloomLayers = 4,
            BloomAlpha = 0.02,
            MinRadius = 10,
        }

        local TAU = math.pi * 2
        local GlassColor = Color3.fromRGB(232, 240, 255)
        local CyanColor = Color3.fromRGB(110, 205, 255)
        local PinkColor = Color3.fromRGB(255, 150, 205)
        local White = Color3.new(1, 1, 1)

        local R, Scale, OrbitA, OrbitB = 0, 1, 1, 1
        local cx, cy = 0, 0
        local centered = {}

        local function newCircle(z, sides, filled)
            local c = Drawing.new("Circle")
            objects[#objects + 1] = c
            c.Filled = filled
            c.NumSides = sides
            c.ZIndex = z
            c.Visible = true
            c.Radius = 1
            return c
        end

        local tint = newCircle(0, 96, true)
        tint.Color = GlassColor
        tint.Transparency = Config.TintTransparency
        centered[#centered + 1] = tint

        local function newBlobs(count, z, alpha)
            local blobs = {}
            for i = 1, count do
                local circles = {}
                for s = 1, Config.BlobSteps do
                    local c = newCircle(z, 64, true)
                    c.Transparency = alpha
                    circles[s] = c
                end
                blobs[i] = circles
            end
            return blobs
        end

        local blobsA = newBlobs(Config.BlobsA, 1, Config.BlobAlphaA)
        local blobsB = newBlobs(Config.BlobsB, 2, Config.BlobAlphaB)

        local bloom = {}
        for j = 1, Config.BloomLayers do
            local c = newCircle(3, 64, true)
            c.Color = White
            c.Transparency = Config.BloomAlpha
            bloom[j] = c
            centered[#centered + 1] = c
        end

        local ringSpecs = {
            { z = 4, outer = 0, thickness = 12, color = GlassColor, opacity = 0.09 },
            { z = 5, outer = -2, thickness = 10, color = GlassColor, opacity = 0.08 },
            { z = 6, outer = 0, thickness = 7, color = GlassColor, opacity = 0.22 },
            { z = 7, outer = -1, thickness = 1.2, color = CyanColor, opacity = 0.40 },
            { z = 7, outer = -4, thickness = 1.2, color = PinkColor, opacity = 0.40 },
            { z = 7, outer = -9.5, thickness = 1, color = White, opacity = 0.16 },
            { z = 8, outer = 0, thickness = 1.5, color = White, opacity = 0.35 },
        }
        local rings = {}
        for _, spec in ipairs(ringSpecs) do
            local c = newCircle(spec.z, Config.RingSides, false)
            c.Color = spec.color
            c.Transparency = spec.opacity
            centered[#centered + 1] = c
            rings[#rings + 1] = { circle = c, spec = spec }
        end

        local function newGlint(sizes, opacities)
            local glint = {}
            for s = 1, #sizes do
                local c = newCircle(9, 32, true)
                c.Color = White
                c.Transparency = opacities[s]
                glint[s] = c
            end
            return glint
        end

        local glintMainSizes = { 15, 10, 6, 3 }
        local glintRimSizes = { 12, 8, 4 }
        local glintMain = newGlint(glintMainSizes, { 0.05, 0.07, 0.12, 0.25 })
        local glintRim = newGlint(glintRimSizes, { 0.04, 0.06, 0.10 })

        local function setBlobRadius(blobs, base)
            for _, circles in ipairs(blobs) do
                for s, c in ipairs(circles) do
                    c.Radius = base * (1 - 0.18 * (s - 1))
                end
            end
        end

        local function applyRadius(r)
            R = r
            Scale = R / 180
            OrbitA = R * 0.38
            OrbitB = R * 0.2
            tint.Radius = R - 4
            setBlobRadius(blobsA, R - 4 - OrbitA)
            setBlobRadius(blobsB, R * 0.5)
            for j, c in ipairs(bloom) do
                c.Radius = R * (0.96 - 0.2 * (j - 1))
            end
            for _, ring in ipairs(rings) do
                local t = math.min(ring.spec.thickness, R * 0.4)
                ring.circle.Thickness = t
                ring.circle.Radius = math.max(R + ring.spec.outer - t / 2, 1)
            end
            for s, c in ipairs(glintMain) do c.Radius = glintMainSizes[s] * Scale end
            for s, c in ipairs(glintRim) do c.Radius = glintRimSizes[s] * Scale end
        end

        local function place(group, angle, distance, center)
            local pos = Vector2.new(center.X + math.cos(angle) * distance, center.Y + math.sin(angle) * distance)
            for _, c in ipairs(group) do
                c.Position = pos
            end
        end

        local function layout(center)
            cx, cy = center.X, center.Y
            for _, c in ipairs(centered) do
                c.Position = center
            end
            place(glintMain, Config.LightAngle, R - glintMainSizes[1] * Scale, center)
            place(glintRim, Config.LightAngle + math.pi, R - glintRimSizes[1] * Scale, center)
        end

        local function updateBlobs(blobs, orbit, spinTurns, hueShift, alpha)
            local count = #blobs
            for i, circles in ipairs(blobs) do
                local a = ((i - 1) / count + spinTurns) * TAU
                local pos = Vector2.new(cx + math.cos(a) * orbit, cy + math.sin(a) * orbit)
                local color = Color3.fromHSV((((i - 1) / count) + hueShift) % 1, Config.Saturation, 1)
                for s = 1, #circles do
                    local c = circles[s]
                    c.Position = pos
                    c.Color = color
                    c.Transparency = alpha
                end
            end
        end

        applyRadius(math.max(Settings.FOVRadius, Config.MinRadius))

        local lastCenter
        local start = os.clock()
        return RunService.RenderStepped:Connect(function()
            local cam = workspace.CurrentCamera
            if not cam then
                return
            end

            local target = math.max(Settings.FOVRadius, Config.MinRadius)
            if target ~= R then
                applyRadius(target)
                lastCenter = nil
            end

            local center = API.GetFovCenter() + Config.CenterOffset
            if center ~= lastCenter then
                layout(center)
                lastCenter = center
            end

            local t = os.clock() - start
            local pulse = 0.9 + 0.1 * math.sin(t * 0.9)
            local hue = t * Config.HueHz

            updateBlobs(blobsA, OrbitA, t * Config.SpinHzA, hue, Config.BlobAlphaA * pulse)
            updateBlobs(blobsB, OrbitB, t * Config.SpinHzB, 0.5 / Config.BlobsB - hue, Config.BlobAlphaB * pulse)

            for _, c in ipairs(bloom) do
                c.Transparency = Config.BloomAlpha * pulse
            end
        end)
    end

    local function stop()
        if state.cleanup then
            pcall(state.cleanup)
            state.cleanup = nil
        end
        state.objects = nil
        state.shown = nil
    end

    local FovRing = {}

    function FovRing.Set(enabled)
        stop()
        if not enabled then return true end
        if not Drawing then return false end
        local objects = {}
        local ok, connection = pcall(build, objects)
        if not ok then
            for _, object in ipairs(objects) do
                pcall(function() object:Remove() end)
            end
            return false
        end
        state.objects = objects
        state.cleanup = function()
            connection:Disconnect()
            for _, object in ipairs(objects) do
                object:Remove()
            end
        end
        return true
    end

    local function setShown(visible)
        if state.shown == visible then return end
        state.shown = visible
        for _, object in ipairs(state.objects or {}) do
            object.Visible = visible
        end
    end

    RunService.Heartbeat:Connect(function()
        local want = Settings.FOVEnabled and Settings.FOVModel == "Glass" and not API.FovGlassFailed
        if not want then
            if state.cleanup then stop() end
            return
        end
        if not state.cleanup and not FovRing.Set(true) then
            API.FovGlassFailed = true
            notify("시야각 링 실패", "이 실행기는 Drawing 라이브러리를 지원하지 않아 기본 모델로 전환합니다.", "Error")
            return
        end
        setShown(Settings.Enabled)
    end)

    API.FovRing = FovRing
end

do
    local state = { cleanup = nil, density = 1 }

    local function build()
        local Workspace = workspace

        local Config = {
            AreaSize = 140,
            Height = 45,
            WindX = 0.6,
            WindZ = 0.25,
            Spread = 4,
            FlakeTransparency = 0.08,
            LightInfluence = 0.5,
            LightEmission = 0.25,
            Texture = "",
            FallThrough = 12,
            FallbackDrop = 6,
            CheckInterval = 0.2,
            Layers = {
                { Rate = 500, Size = 0.2, Jitter = 0.08, Speed = 9 },
                { Rate = 300, Size = 0.34, Jitter = 0.1, Speed = 6.5 },
            },
        }

        local keypoint = NumberSequenceKeypoint.new

        local anchor = Instance.new("Part")
        anchor.Name = "SnowEmitter"
        anchor.Anchored = true
        anchor.CanCollide = false
        anchor.CanQuery = false
        anchor.CanTouch = false
        anchor.CastShadow = false
        anchor.Transparency = 1
        anchor.Size = Vector3.new(Config.AreaSize, 1, Config.AreaSize)

        local emitters = {}
        for i, spec in ipairs(Config.Layers) do
            local emitter = Instance.new("ParticleEmitter")
            emitter.EmissionDirection = Enum.NormalId.Bottom
            emitter.Color = ColorSequence.new(Color3.new(1, 1, 1))
            emitter.Size = NumberSequence.new({
                keypoint(0, spec.Size, spec.Jitter),
                keypoint(1, spec.Size, spec.Jitter),
            })
            emitter.Transparency = NumberSequence.new({
                keypoint(0, 1),
                keypoint(0.08, Config.FlakeTransparency),
                keypoint(0.85, Config.FlakeTransparency),
                keypoint(1, 1),
            })
            emitter.LightEmission = Config.LightEmission
            emitter.LightInfluence = Config.LightInfluence
            emitter.Speed = NumberRange.new(spec.Speed * 0.85, spec.Speed * 1.15)
            emitter.SpreadAngle = Vector2.new(Config.Spread, Config.Spread)
            emitter.Acceleration = Vector3.new(Config.WindX, 0, Config.WindZ)
            emitter.Rotation = NumberRange.new(0, 360)
            emitter.RotSpeed = NumberRange.new(-40, 40)
            emitter.Drag = 0
            emitter.LockedToPart = false
            emitter.Rate = spec.Rate * state.density
            emitter.Lifetime = NumberRange.new(4, 5)
            if Config.Texture ~= "" then
                emitter.Texture = Config.Texture
            end
            emitter.Parent = anchor
            emitters[i] = emitter
        end

        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude

        local nextCheck = 0
        local connection = RunService.RenderStepped:Connect(function()
            local cam = Workspace.CurrentCamera
            if not cam then
                return
            end
            if anchor.Parent ~= cam then
                anchor.Parent = cam
            end

            local pos = cam.CFrame.Position
            anchor.CFrame = CFrame.new(pos.X, pos.Y + Config.Height, pos.Z)

            local now = os.clock()
            if now < nextCheck then
                return
            end
            nextCheck = now + Config.CheckInterval

            local character = player.Character
            params.FilterDescendantsInstances = character and { character } or {}

            local ground = Workspace:Raycast(pos, Vector3.new(0, -300, 0), params)
            local groundY = ground and ground.Position.Y or (pos.Y - Config.FallbackDrop)
            local drop = pos.Y + Config.Height - groundY + Config.FallThrough

            for i, emitter in ipairs(emitters) do
                local spec = Config.Layers[i]
                emitter.Rate = spec.Rate * state.density
                local life = math.max(drop / spec.Speed, 0.5)
                emitter.Lifetime = NumberRange.new(life * 0.9, life * 1.1)
            end
        end)

        return function()
            connection:Disconnect()
            anchor:Destroy()
        end
    end

    local Snow = {}

    function Snow.Set(enabled)
        if state.cleanup then
            pcall(state.cleanup)
            state.cleanup = nil
        end
        if not enabled then return true end
        local ok, cleanup = pcall(build)
        if not ok then return false end
        state.cleanup = cleanup
        return true
    end

    function Snow.SetDensity(multiplier)
        state.density = multiplier
    end

    API.Snow = Snow
end

local S = API.Aura.S

local Window = LiquidGlass:CreateWindow({ Title="호시노", Subtitle="프리미엄", Icon="bolt" })

local function addTab(title, icon)
    local ok, tab = pcall(function() return Window:AddTab({ Title=title, Icon=icon }) end)
    if ok and tab then return tab end
    return Window:AddTab({ Title=title })
end

local function dropdownFrom(section, title, list, defaultValue, onChange)
    local labels, map, defaultLabel = {}, {}, nil
    for _, e in ipairs(list) do
        labels[#labels + 1] = e[1]
        map[e[1]] = e[2]
        if e[2] == defaultValue then defaultLabel = e[1] end
    end
    return section:AddDropdown({
        Title=title, Values=labels, Default=defaultLabel or labels[1],
        Callback=function(label)
            local v = map[label]
            if v ~= nil then onChange(v) end
        end,
    })
end

local function withNone(list)
    local out = { {"없음", "None"} }
    for _, e in ipairs(list) do out[#out + 1] = e end
    return out
end

local function toggleOf(section, title, key, extra)
    section:AddToggle({
        Title=title, Default=Settings[key],
        Callback=function(on)
            Settings[key] = on
            if extra then extra(on) end
        end,
    })
end

local function sliderOf(section, title, key, min, max, extra)
    section:AddSlider({
        Title=title, Min=min, Max=max, Default=Settings[key],
        Callback=function(v)
            Settings[key] = v
            if extra then extra(v) end
        end,
    })
end

local function weaponToggles(section, list)
    for _, w in ipairs(API.WeaponNames) do
        section:AddToggle({
            Title=w[2], Default=false,
            Callback=function(on)
                local idx = table.find(list, w[1])
                if on and not idx then
                    table.insert(list, w[1])
                elseif not on and idx then
                    table.remove(list, idx)
                end
            end,
        })
    end
end

local AuraTab = addTab("호시노", "home")

local labels, labelToId = {}, {}
for _, m in ipairs(API.Aura.models) do
    labels[#labels + 1] = m.name
    labelToId[m.name]   = m.id
end
if #labels == 0 then labels = { "— 없음 —" } end

AuraTab:AddSection("아우라 모델 선택"):AddDropdown({
    Title="아우라 모델", Values=labels, Default=labels[1],
    Callback=function(label)
        local id = labelToId[label]
        if not id then return end
        S.modelId = id
        API.Aura.rebuild()
    end,
})

local Control = AuraTab:AddSection("아우라 제어 (기본값: 크기 1 / 속도 1 / 발광 1)")
Control:AddToggle({
    Title="아우라 활성화", Default=S.enabled,
    Callback=function(on)
        S.enabled = on
        local c = API.Aura.getController()
        if c then c:applyEnabled(on) end
    end,
})
Control:AddSlider({
    Title="아우라 크기", Min=0.1, Max=3, Default=S.size,
    Callback=function(v)
        S.size = v
        local c = API.Aura.getController()
        if c then c:applySize(v) end
    end,
})
Control:AddSlider({
    Title="애니메이션 속도", Min=0, Max=5, Default=S.speed,
    Callback=function(v)
        S.speed = v
        local c = API.Aura.getController()
        if c then c:applySpeed(v) end
    end,
})
Control:AddSlider({
    Title="발광 강도", Min=0, Max=5, Default=S.glow,
    Callback=function(v)
        S.glow = v
        local c = API.Aura.getController()
        if c then c:applyGlow(v) end
    end,
})

local ColorSec = AuraTab:AddSection("색상 스튜디오 (기본값: 전환 속도 1)")
local MODE_LABELS = { "원래 색상", "무지개", "사용자 지정", "그라디언트" }
local MODE_VALUES = { "Original Color", "Rainbow", "Custom Color", "Gradient" }
local labelToMode = {}
for i, l in ipairs(MODE_LABELS) do labelToMode[l] = MODE_VALUES[i] end

ColorSec:AddDropdown({
    Title="색상 모드", Values=MODE_LABELS, Default=MODE_LABELS[1],
    Callback=function(label)
        local mode = labelToMode[label]
        if not mode then return end
        S.colorMode = mode
        local c = API.Aura.getController()
        if c then c:setColorMode(mode) end
    end,
})
ColorSec:AddColorPicker({
    Title="주 색상", Default=S.primary,
    Callback=function(col)
        S.primary = col
        local c = API.Aura.getController()
        if c then c:setColors(col, S.secondary) end
    end,
})
ColorSec:AddColorPicker({
    Title="보조 색상", Default=S.secondary,
    Callback=function(col)
        S.secondary = col
        local c = API.Aura.getController()
        if c then c:setColors(S.primary, col) end
    end,
})
ColorSec:AddInput({
    Title="HEX 코드 입력", Placeholder="#FF4EA9",
    Callback=function(text)
        local hex = tostring(text):gsub("#", ""):upper()
        if #hex ~= 6 then return end
        local r, g, b = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
        if not (r and g and b) then return end
        local col = Color3.fromRGB(r, g, b)
        S.primary = col
        local c = API.Aura.getController()
        if c then c:setColors(col, S.secondary) end
    end,
})
ColorSec:AddSlider({
    Title="색상 전환 속도", Min=0, Max=5, Default=S.transition,
    Callback=function(v)
        S.transition = v
        local c = API.Aura.getController()
        if c then c.state.transition = v end
    end,
})

local ConfigSec = AuraTab:AddSection("설정 파일 관리")
local selectedConfig, pendingName = nil, ""

local function setDropdownValues(dd, vals)
    if dd.SetValues then pcall(dd.SetValues, dd, vals)
    elseif dd.UpdateValues then pcall(dd.UpdateValues, dd, vals)
    elseif dd.SetOptions then pcall(dd.SetOptions, dd, vals) end
end

local function configValues()
    local l = listConfigs()
    if #l == 0 then return { "— 비어 있음 —" } end
    return l
end

local initVals = configValues()
selectedConfig = (initVals[1] ~= "— 비어 있음 —") and initVals[1] or nil

local configDrop = ConfigSec:AddDropdown({
    Title="설정 파일 선택", Values=initVals, Default=initVals[1],
    Callback=function(name) selectedConfig = (name == "— 비어 있음 —") and nil or name end,
})

local function refreshConfigDropdown(preferred)
    local vals = configValues()
    setDropdownValues(configDrop, vals)
    selectedConfig = preferred or ((vals[1] ~= "— 비어 있음 —") and vals[1] or nil)
end

ConfigSec:AddInput({
    Title="설정 이름 입력", Placeholder="내_아우라",
    Callback=function(t) pendingName = t end,
})

local function serialize()
    return {
        modelId=S.modelId, enabled=S.enabled, size=S.size, speed=S.speed, glow=S.glow,
        colorMode=S.colorMode,
        primary   = { S.primary.R*255,   S.primary.G*255,   S.primary.B*255 },
        secondary = { S.secondary.R*255, S.secondary.G*255, S.secondary.B*255 },
        transition = S.transition,
    }
end

local function applyLoaded(d)
    S.modelId    = d.modelId or S.modelId
    S.enabled    = d.enabled ~= false
    S.size       = d.size  or 1
    S.speed      = d.speed or 1
    S.glow       = d.glow  or 1
    S.colorMode  = d.colorMode or "Original Color"
    if d.primary   then S.primary   = Color3.fromRGB(d.primary[1],   d.primary[2],   d.primary[3])   end
    if d.secondary then S.secondary = Color3.fromRGB(d.secondary[1], d.secondary[2], d.secondary[3]) end
    S.transition = d.transition or 1
    API.Aura.rebuild()
end

local function showConfirm(title, content, onYes)
    if LiquidGlass.Dialogue then
        local ok = pcall(function()
            LiquidGlass:Dialogue({
                Title=title, Content=content,
                Buttons = { {Title="확인", Callback=onYes}, {Title="취소"} },
            })
        end)
        if ok then return end
    end
    onYes()
end

ConfigSec:AddButton({
    Title="설정 불러오기",
    Callback=function()
        if not selectedConfig then return notify("불러오기 실패", "선택된 설정이 없습니다.", "Error") end
        local data, err = readConfig(selectedConfig)
        if not data then return notify("불러오기 실패", tostring(err), "Error") end
        applyLoaded(data)
        notify("불러오기 완료", '설정 "' .. selectedConfig .. '"을(를) 적용했습니다.')
    end,
})

ConfigSec:AddButton({
    Title="설정 저장",
    Callback=function()
        local name = (pendingName ~= "" and pendingName) or selectedConfig
        if not name then return notify("저장 실패", "설정 이름을 입력하세요.", "Error") end
        local function doSave()
            local ok, err = writeConfig(name, serialize())
            if ok then
                refreshConfigDropdown(name)
                notify("저장 완료", '설정 "' .. name .. '"을(를) 저장했습니다.')
            else
                notify("저장 실패", tostring(err), "Error")
            end
        end
        if isfile(configPath(name)) then
            showConfirm("덮어쓰기 확인", '설정 "' .. name .. '"이(가) 이미 존재합니다. 덮어쓸까요?', doSave)
        else
            doSave()
        end
    end,
})

ConfigSec:AddButton({
    Title="설정 삭제",
    Callback=function()
        if not selectedConfig then return notify("삭제 실패", "선택된 설정이 없습니다.", "Error") end
        local target = selectedConfig
        showConfirm("삭제 확인", '설정 "' .. target .. '"을(를) 정말 삭제하시겠습니까?', function()
            local ok, err = deleteConfig(target)
            if ok then
                refreshConfigDropdown()
                notify("삭제 완료", '설정 "' .. target .. '"을(를) 삭제했습니다.')
            else
                notify("삭제 실패", tostring(err), "Error")
            end
        end)
    end,
})

local AimTab = addTab("조준", "target")

local AimMain = AimTab:AddSection("사일런트 에임 (E 또는 왼쪽 Ctrl로 켜기/끄기)")
toggleOf(AimMain, "사일런트 에임 활성화", "Enabled")
dropdownFrom(AimMain, "조준 부위", {
    {"머리", "Head"}, {"몸통", "Torso"}, {"루트 파트", "HumanoidRootPart"}, {"무작위", "Random"},
}, Settings.TargetPart, function(v) Settings.TargetPart = v end)
dropdownFrom(AimMain, "후킹 방식", {
    {"Raycast", "Raycast"},
    {"FindPartOnRay", "FindPartOnRay"},
    {"FindPartOnRayWithIgnoreList", "FindPartOnRayWithIgnoreList"},
    {"FindPartOnRayWithWhitelist", "FindPartOnRayWithWhitelist"},
}, Settings.Method, function(v) Settings.Method = v end)
dropdownFrom(AimMain, "대상 선정 기준", {
    {"시야각 기준", "FOV"}, {"거리 기준", "Distance"},
}, Settings.AimMode, function(v) Settings.AimMode = v end)
sliderOf(AimMain, "명중 확률 (%)", "HitChance", 0, 100)
sliderOf(AimMain, "탄 분산 (0 = 정중앙)", "AimSpread", 0, 1)
sliderOf(AimMain, "이동 예측 보정 (초, 미보정)", "AimPrediction", 0, 0.3)
sliderOf(AimMain, "대상 유지 시간 (초)", "TargetGrace", 0, 1)
sliderOf(AimMain, "부드럽게 보정 (0 = 즉시)", "Smoothing", 0, 1)
sliderOf(AimMain, "최대 조준 거리", "SilentAimRange", 50, 2000)
toggleOf(AimMain, "자동 사격", "Autoshoot")
toggleOf(AimMain, "벽 관통 사격 (월뱅)", "WallbangEnabled")
toggleOf(AimMain, "월뱅 디버그 로그 (콘솔)", "WallbangDebug")

local AimCheck = AimTab:AddSection("대상 조건")
toggleOf(AimCheck, "벽 뒤 대상 제외", "VisibleCheck")
toggleOf(AimCheck, "같은 팀 제외", "TeamCheck")
toggleOf(AimCheck, "친구 제외", "FriendCheck")
toggleOf(AimCheck, "보호막 대상 제외", "ForceFieldCheck")
toggleOf(AimCheck, "적대 상태 수감자만 (경찰·범죄자일 때)", "HostileCheck")
toggleOf(AimCheck, "무단 침입 수감자만 (경찰·범죄자일 때)", "TrespassCheck")
AimCheck:AddToggle({
    Title="수감자 포함", Default=Settings.TargetTeams.Inmates,
    Callback=function(on) Settings.TargetTeams.Inmates = on end,
})
AimCheck:AddToggle({
    Title="경찰 포함", Default=Settings.TargetTeams.Guards,
    Callback=function(on) Settings.TargetTeams.Guards = on end,
})
AimCheck:AddToggle({
    Title="범죄자 포함", Default=Settings.TargetTeams.Criminals,
    Callback=function(on) Settings.TargetTeams.Criminals = on end,
})

local AimFov = AimTab:AddSection("시야각 원")
toggleOf(AimFov, "시야각 원 표시", "FOVEnabled")
dropdownFrom(AimFov, "시야각 모델", {
    {"기본 원", "Basic"}, {"액체 유리", "Glass"},
}, Settings.FOVModel, function(v)
    Settings.FOVModel = v
    if v == "Glass" then API.FovGlassFailed = false end
end)
sliderOf(AimFov, "시야각 원 반지름", "FOVRadius", 10, 500)
sliderOf(AimFov, "시야각 원 두께 (기본 모델)", "FOVThickness", 1, 10)
AimFov:AddColorPicker({
    Title="시야각 원 색상 (기본 모델)", Default=Settings.FOVColor,
    Callback=function(c) API.SetFOVColor(c) end,
})

local AimList = AimTab:AddSection("대상 지정 (이름을 쉼표로 구분)")
AimList:AddInput({
    Title="지정 대상 이름", Placeholder="이름1, 이름2",
    Callback=function(t) API.SetTargetPlayers(t) end,
})
AimList:AddInput({
    Title="제외할 이름", Placeholder="이름1, 이름2",
    Callback=function(t) API.SetIgnorePlayers(t) end,
})

local VisualTab = addTab("시각", "eye")

local EspSec = VisualTab:AddSection("플레이어 표시 (ESP)")
EspSec:AddToggle({
    Title="ESP 활성화", Default=Settings.ESPEnabled,
    Callback=function(on) API.SetESPEnabled(on) end,
})
toggleOf(EspSec, "이름표 표시", "ESPNamesEnabled", function() API.RefreshESPNames() end)
sliderOf(EspSec, "이름표 글자 크기", "ESPNameTextSize", 8, 30)
EspSec:AddColorPicker({
    Title="이름표 글자 색상", Default=Settings.ESPTextColor,
    Callback=function(c) Settings.ESPTextColor = c end,
})
EspSec:AddColorPicker({
    Title="대상 강조 색상", Default=Settings.ESPTargetColor,
    Callback=function(c) Settings.ESPTargetColor = c end,
})
toggleOf(EspSec, "대상 문구 표시", "ESPTargetNameEnabled")
EspSec:AddInput({
    Title="대상 문구", Placeholder="대상",
    Callback=function(t) API.SetTargetCustomText(t) end,
})
sliderOf(EspSec, "대상 문구 글자 크기", "ESPTargetNameTextSize", 8, 30)
EspSec:AddColorPicker({
    Title="대상 문구 색상", Default=Settings.ESPTargetTextColor,
    Callback=function(c) Settings.ESPTargetTextColor = c end,
})

local TracerSec = VisualTab:AddSection("추적선")
toggleOf(TracerSec, "추적선 활성화 (ESP 필요)", "TracerESPEnabled")
toggleOf(TracerSec, "현재 대상만 표시", "TracerTargetOnly")
sliderOf(TracerSec, "추적선 두께", "TracerThickness", 0.05, 1)
TracerSec:AddColorPicker({
    Title="대상 추적선 색상", Default=Settings.TracerColor,
    Callback=function(c) Settings.TracerColor = c end,
})

local WorldSec = VisualTab:AddSection("카메라와 환경")
toggleOf(WorldSec, "카메라 시야각 변경", "CameraFOVEnabled")
sliderOf(WorldSec, "카메라 시야각", "CameraFOV", 30, 120)
dropdownFrom(WorldSec, "하늘 배경", withNone({
    {"회색 하늘", "GraySkybox"},
    {"2knw·Donk666 하늘", "Donk666"},
    {"눈 내리는 하늘", "Snow"},
    {"만화 하늘", "Cartoon"},
    {"린스 하늘", "Lince"},
    {"빨간 하늘", "Red"},
    {"슬램 하늘", "Slam"},
    {"초록 눈알 하늘", "GreenEyeball"},
    {"모리오 하늘", "Morioh"},
    {"비 오는 하늘", "Rainy"},
    {"러스크 하늘", "Rusk1ddski"},
}), "None", function(v) API.SetSkybox(v) end)
WorldSec:AddColorPicker({
    Title="안개 색상", Default=Lighting.FogColor,
    Callback=function(c) API.SetFogColor(c) end,
})
WorldSec:AddToggle({
    Title="월드 눈 내리기", Default=false,
    Callback=function(on)
        if not API.Snow.Set(on) then
            notify("눈 효과 실패", "눈 파티클을 만들지 못했습니다.", "Error")
        end
    end,
})
WorldSec:AddSlider({
    Title="눈 양 (배율)", Min=0.2, Max=3, Default=1,
    Callback=function(v) API.Snow.SetDensity(v) end,
})

do

    local CatalogItems = {
        { name = "반짝이는 천사 날개", id = 192557913,
            mesh = { MeshId = "rbxassetid://192551369", TextureId = "rbxassetid://192551430", Attachment = "BodyBackAttachment",
            Offset = CFrame.new(0, -1.60000014, -0.600272417), Scale = Vector3.new(1, 1, 1) } },
        { name = "고스디리", id = 183468963,
            mesh = { MeshId = "rbxassetid://1474596", TextureId = "rbxassetid://178262783", Attachment = "HatAttachment",
            Offset = CFrame.new(0, 0.199999809, -0.000272244215), Scale = Vector3.new(0.5, 0.5, 0.5) } },
        { name = "둠세카", id = 132809431,
            mesh = { MeshId = "rbxassetid://1474596", TextureId = "rbxassetid://132806413", Attachment = "HatAttachment",
            Offset = CFrame.new(0, 0.199999809, -0.000272244215), Scale = Vector3.new(0.5, 0.5, 0.5) } },
        { name = "더 두세카", id = 1474657,
            mesh = { MeshId = "rbxassetid://1474596", TextureId = "rbxassetid://1474595", Attachment = "HatAttachment",
            Offset = CFrame.new(0, 0.199999809, -0.000272244215), Scale = Vector3.new(0.5, 0.5, 0.5) } },
        { name = "폭풍 하늘의 폭풍가르기 뿔", id = 76479271580913 },
        { name = "독성 황무지의 중독된 뿔", id = 1744060292,
            mesh = { MeshId = "rbxassetid://215680403", TextureId = "rbxassetid://1744057070", Attachment = "HatAttachment",
            Offset = CFrame.new(0, -0.700000286, -0.000272244215), Scale = Vector3.new(1, 1, 1) } },
        { name = "혹한 평원의 얼어붙은 뿔", id = 74891470,
            mesh = { MeshId = "rbxassetid://215680403", TextureId = "rbxassetid://658646189", Attachment = "HatAttachment",
            Offset = CFrame.new(0, -0.700000286, -0.000272244215), Scale = Vector3.new(1, 1, 1) } },
        { name = "지하세계의 불타는 뿔", id = 215718515,
            mesh = { MeshId = "rbxassetid://215680403", TextureId = "rbxassetid://215676264", Attachment = "HatAttachment",
            Offset = CFrame.new(0, -0.700000286, -0.000272244215), Scale = Vector3.new(1, 1, 1) } },
        { name = "8비트 왕관", id = 10159600649,
            mesh = { MeshId = "rbxassetid://10138606900", TextureId = "rbxassetid://10138606949", Attachment = "HatAttachment",
            Offset = CFrame.new(0.0303218365, -0.138028622, 0.0524950027), Scale = Vector3.new(2.5, 2.5, 2.5) } },
        { name = "8비트 추가 목숨", id = 10159606132,
            mesh = { MeshId = "rbxassetid://10146991265", TextureId = "rbxassetid://10146991288", Attachment = "HatAttachment",
            Offset = CFrame.new(-0.0225315094, -1.05213594, -0.0898780823), Scale = Vector3.new(1.75, 1.75, 1.75) } },
        { name = "8비트 체력 바", id = 10159610478,
            mesh = { MeshId = "rbxassetid://10138542374", TextureId = "rbxassetid://10138542409", Attachment = "HatAttachment",
            Offset = CFrame.new(-0.0177948475, -1.44727468, -0.00599384308), Scale = Vector3.new(2.3, 2.3, 2.3) } },
        { name = "8비트 얼룩 고양이", id = 10159617728,
            mesh = { MeshId = "rbxassetid://10138267681", TextureId = "rbxassetid://10138267708", Attachment = "LeftCollarAttachment",
            Offset = CFrame.new(-0.0333800316, -0.415177345, 0.371409416), Scale = Vector3.new(1.5, 1.5, 1.5) } },
        { name = "8비트 로블록스 코인", id = 10159622004,
            mesh = { MeshId = "rbxassetid://10137325131", TextureId = "rbxassetid://10137325168", Attachment = "HatAttachment",
            Offset = CFrame.new(-0.0246090889, -1.69265938, 0.0369081497), Scale = Vector3.new(2, 2, 2) } },
        { name = "엑스트라 도미노 실크햇", id = 17266399676,
            mesh = { MeshId = "rbxassetid://17255027182", TextureId = "rbxassetid://17255027387", Attachment = "HatAttachment",
            Offset = CFrame.new(0, -0.579997063, 0), Scale = Vector3.new(1, 1, 1) } },
        { name = "황금빛 반짝이는 날개", id = 417456127,
            mesh = { MeshId = "rbxassetid://192551369", TextureId = "rbxassetid://417201568", Attachment = "BodyBackAttachment",
            Offset = CFrame.new(0, -1.60000014, -0.600272417), Scale = Vector3.new(1, 1, 1) } },
        { name = "눈의 여왕 목걸이", id = 187998056,
            mesh = { MeshId = "rbxassetid://187996568", TextureId = "rbxassetid://187996632", Attachment = "NeckAttachment",
            Offset = CFrame.new(0, 0.599999666, 0.149727643), Scale = Vector3.new(1.05, 1.05, 1.05) } },
    }

    local equippedById = {}
    local wanted = {}

    local InsertService = game:GetService("InsertService")

    local function loadObjects(id)
        local ok, result = pcall(function()
            return game:GetObjects(string.format("rbxassetid://%d", id))
        end)
        if ok and type(result) == "table" and #result > 0 then return result end
        local firstError = ok and "빈 결과" or tostring(result)
        local ok2, model = pcall(function() return InsertService:LoadAsset(id) end)
        if ok2 and typeof(model) == "Instance" then return { model } end
        return nil, "GetObjects: " .. firstError .. " / LoadAsset: " .. tostring(model)
    end

    local function loadAccessory(id)
        local objects, err = loadObjects(id)
        if not objects then return nil, err end
        local accessory
        local classes = {}
        for _, object in ipairs(objects) do
            classes[#classes + 1] = object.ClassName
            if not accessory then
                accessory = object:IsA("Accessory") and object or object:FindFirstChildWhichIsA("Accessory", true)
            end
        end
        if accessory then accessory.Parent = nil end
        for _, object in ipairs(objects) do
            if object ~= accessory then pcall(object.Destroy, object) end
        end
        if not accessory then
            return nil, "Accessory 없음 (받은 클래스: " .. table.concat(classes, ", ") .. ")"
        end
        return accessory
    end

    local function buildLocalAccessory(item)
        local spec = item.mesh
        if not (spec and spec.MeshId and spec.Attachment) then return nil end
        local accessory = Instance.new("Accessory")
        accessory.Name = item.name
        local handle = Instance.new("Part")
        handle.Name = "Handle"
        handle.Size = spec.Size or Vector3.new(1, 1, 1)
        handle.CanCollide = false
        handle.Massless = true
        local mesh = Instance.new("SpecialMesh")
        mesh.MeshType = Enum.MeshType.FileMesh
        mesh.MeshId = spec.MeshId
        mesh.TextureId = spec.TextureId or ""
        mesh.Scale = spec.Scale or Vector3.new(1, 1, 1)
        mesh.Parent = handle
        local attachment = Instance.new("Attachment")
        attachment.Name = spec.Attachment
        attachment.CFrame = spec.Offset or CFrame.new()
        attachment.Parent = handle
        handle.Parent = accessory
        return accessory
    end

    local function ensureWeld(character, accessory)
        local handle = accessory:FindFirstChild("Handle")
        if not handle then return end
        for _, child in ipairs(handle:GetChildren()) do
            if child:IsA("JointInstance") or child:IsA("WeldConstraint") then return end
        end
        for _, handleAttachment in ipairs(handle:GetChildren()) do
            if handleAttachment:IsA("Attachment") then
                for _, d in ipairs(character:GetDescendants()) do
                    if d:IsA("Attachment") and d.Name == handleAttachment.Name
                        and d.Parent:IsA("BasePart") and not d:FindFirstAncestorOfClass("Accessory") then
                        local weld = Instance.new("Weld")
                        weld.Name = "AccessoryWeld"
                        weld.Part0 = handle
                        weld.Part1 = d.Parent
                        weld.C0 = handleAttachment.CFrame
                        weld.C1 = d.CFrame
                        weld.Parent = handle
                        return
                    end
                end
            end
        end
    end

    local function transplantEffects(accessory, item)
        local source = loadAccessory(item.id)
        if not source then return end
        local sourceHandle = source:FindFirstChild("Handle")
        local handle = accessory:FindFirstChild("Handle")
        if sourceHandle and handle and accessory.Parent then
            local mainName = item.mesh and item.mesh.Attachment
            local map, clones = {}, {}
            for _, child in ipairs(sourceHandle:GetChildren()) do
                local skip = child:IsA("DataModelMesh") or child:IsA("JointInstance")
                    or child:IsA("WeldConstraint") or child:IsA("TouchTransmitter")
                    or child:IsA("SurfaceAppearance") or child:IsA("LuaSourceContainer")
                    or (child:IsA("Attachment") and child.Name == mainName)
                if not skip then
                    local clone = child:Clone()
                    map[child] = clone
                    local originals, copies = child:GetDescendants(), clone:GetDescendants()
                    for i, descendant in ipairs(originals) do map[descendant] = copies[i] end
                    clones[#clones + 1] = clone
                end
            end
            local mainAttachment = mainName and handle:FindFirstChild(mainName)
            local function remap(attachment)
                if not attachment then return nil end
                if map[attachment] then return map[attachment] end
                if attachment.Name == mainName then return mainAttachment end
                return attachment
            end
            for _, clone in ipairs(clones) do
                local all = clone:GetDescendants()
                all[#all + 1] = clone
                for _, d in ipairs(all) do
                    if d:IsA("LuaSourceContainer") then
                        d:Destroy()
                    elseif d:IsA("Beam") or d:IsA("Trail") then
                        d.Attachment0 = remap(d.Attachment0)
                        d.Attachment1 = remap(d.Attachment1)
                    end
                end
                clone.Parent = handle
            end
        end
        source:Destroy()
    end

    local function equip(character, item)
        local id = item.id
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if not humanoid then return false, "캐릭터를 찾을 수 없습니다" end
        local current = equippedById[id]
        if current and current.Parent == character then return true end
        local accessory, err = buildLocalAccessory(item)
        local builtLocally = accessory ~= nil
        if not accessory then accessory, err = loadAccessory(id) end
        if not accessory then return false, err end
        if not wanted[id] or player.Character ~= character then
            accessory:Destroy()
            return true
        end
        local added, addError = pcall(function() humanoid:AddAccessory(accessory) end)
        if not added then
            local parented = pcall(function() accessory.Parent = character end)
            if not parented or accessory.Parent ~= character then
                accessory:Destroy()
                return false, "장착 실패: " .. tostring(addError)
            end
        end
        equippedById[id] = accessory
        task.wait()
        if accessory.Parent == character then ensureWeld(character, accessory) end
        if builtLocally then task.spawn(transplantEffects, accessory, item) end
        return true
    end

    API.CatalogItems = CatalogItems

    API.SetCatalogItemEnabled = function(item, on)
        local id = item.id
        if not id then
            notify("아이템 장착", item.name .. ": 에셋 ID가 아직 없습니다", "Error")
            return
        end
        if on then
            wanted[id] = item
            notify("아이템 장착", item.name .. " 불러오는 중...", "Info")
            task.spawn(function()
                local ok, err = equip(player.Character, item)
                if ok then
                    notify("아이템 장착", item.name .. " 장착 완료", "Success")
                else
                    wanted[id] = nil
                    notify("아이템 장착", item.name .. ": " .. tostring(err), "Error")
                end
            end)
        else
            wanted[id] = nil
            local accessory = equippedById[id]
            equippedById[id] = nil
            if accessory then pcall(accessory.Destroy, accessory) end
        end
    end

    player.CharacterAdded:Connect(function(character)
        table.clear(equippedById)
        task.wait(1)
        for _, item in pairs(wanted) do
            task.spawn(equip, character, item)
        end
    end)
end

local CharTab = addTab("캐릭터", "user")

local MoveSec = CharTab:AddSection("이동과 상태")
MoveSec:AddToggle({
    Title="벽 통과", Default=Settings.NoclipEnabled,
    Callback=function(on) API.SetNoclipEnabled(on) end,
})
MoveSec:AddToggle({
    Title="무한 점프", Default=Settings.InfiniteJumpEnabled,
    Callback=function(on) API.SetInfiniteJumpEnabled(on) end,
})
MoveSec:AddToggle({
    Title="무한 스태미나", Default=Settings.InfiniteStamina,
    Callback=function(on) API.SetInfiniteStamina(on) end,
})
MoveSec:AddToggle({
    Title="앉기 방지", Default=Settings.AntiSitEnabled,
    Callback=function(on) API.SetAntiSitEnabled(on) end,
})
MoveSec:AddToggle({
    Title="테이저 무효화", Default=false,
    Callback=function(on) API.SetAntiTaseEnabled(on) end,
})
sliderOf(MoveSec, "회전 속도 (0 = 끔)", "SpinbotSpeed", 0, 60)

local InvisSec = CharTab:AddSection("투명화")
InvisSec:AddToggle({
    Title="투명화", Default=Settings.InvisibleEnabled,
    Callback=function(on) API.SetInvisibleEnabled(on) end,
})
InvisSec:AddToggle({
    Title="다른 플레이어 투명화 방지", Default=Settings.AntiInvisibleEnabled,
    Callback=function(on) API.SetAntiInvisibleEnabled(on) end,
})

local LookSec = CharTab:AddSection("외형")
LookSec:AddToggle({
    Title="머리 없애기", Default=Settings.HeadlessEnabled,
    Callback=function(on) API.SetHeadlessEnabled(on) end,
})
LookSec:AddToggle({
    Title="코블록스 오른쪽 다리", Default=Settings.KorbloxEnabled,
    Callback=function(on) API.SetKorbloxEnabled(on) end,
})

local CatalogSec = CharTab:AddSection("카탈로그 아이템 장착")
for _, item in ipairs(API.CatalogItems) do
    CatalogSec:AddToggle({
        Title = item.id and item.name or (item.name .. " (ID 없음)"), Default = false,
        Callback = function(on) API.SetCatalogItemEnabled(item, on) end,
    })
end

local WeaponTab = addTab("무기", "sword")

local ModSec = WeaponTab:AddSection("총기 모드")
ModSec:AddToggle({
    Title="총기 모드 활성화", Default=Settings.GunModEnabled,
    Callback=function(on) API.SetGunModEnabled(on) end,
})
ModSec:AddToggle({
    Title="연사", Default=Settings.AutoFire,
    Callback=function(on) API.SetGunModAutoFire(on) end,
})
ModSec:AddToggle({
    Title="빠른 연사 속도", Default=Settings.FastFirerateEnabled,
    Callback=function(on) API.SetGunModFastFirerate(on) end,
})
ModSec:AddSlider({
    Title="발사 간격 (초)", Min=0.01, Max=1, Default=Settings.FireRateValue,
    Callback=function(v) API.SetGunModFireRate(v) end,
})
ModSec:AddToggle({
    Title="자동 장전", Default=Settings.AutoReloadEnabled,
    Callback=function(on) API.SetAutoReloadEnabled(on) end,
})

local SwitchSec = WeaponTab:AddSection("총기 빠른 교체")
SwitchSec:AddToggle({
    Title="총기 빠른 교체", Default=Settings.GunSwitchEnabled,
    Callback=function(on) API.ToggleGunSwitch(on) end,
})
toggleOf(SwitchSec, "보유한 모든 총기 순환", "GunSwitchCycleAll")
sliderOf(SwitchSec, "교체 간격 (초)", "GunSwitchDelay", 0.01, 1)
weaponToggles(SwitchSec, Settings.GunSwitchList)

local HitboxSec = WeaponTab:AddSection("히트박스 확장")
toggleOf(HitboxSec, "히트박스 확장 활성화", "HitboxExpanderEnabled")
toggleOf(HitboxSec, "같은 팀 제외", "HitboxTeamCheck")
sliderOf(HitboxSec, "히트박스 크기", "HitboxSize", 1, 25)
sliderOf(HitboxSec, "히트박스 투명도", "HitboxTransparency", 0, 1)
dropdownFrom(HitboxSec, "히트박스 모양", {
    {"상자", "Box"}, {"구", "Ball"},
}, Settings.HitboxShape, function(v) Settings.HitboxShape = v end)

local GiveSec = WeaponTab:AddSection("무기 획득")
toggleOf(GiveSec, "리스폰 시 자동 획득", "AutoGetWeapons")
weaponToggles(GiveSec, Settings.GetWeaponsList)
GiveSec:AddButton({
    Title="선택한 무기 획득",
    Callback=function() API.GetWeapons() end,
})

local SkinSec = WeaponTab:AddSection("무기 스킨")
SkinSec:AddToggle({
    Title="무기 색상 적용", Default=false,
    Callback=function(on) API.SetWeaponColorEnabled(on) end,
})
SkinSec:AddColorPicker({
    Title="무기 색상", Default=Color3.fromRGB(255, 255, 255),
    Callback=function(c) API.SetWeaponColorRGB(c) end,
})
SkinSec:AddSlider({
    Title="무기 투명도", Min=0, Max=1, Default=0,
    Callback=function(v) API.SetWeaponTransparency(v) end,
})
dropdownFrom(SkinSec, "무기 재질", {
    {"매끈한 플라스틱", "SmoothPlastic"},
    {"보호막", "ForceField"},
    {"다이아몬드 플레이트", "DiamondPlate"},
    {"금속", "Metal"},
    {"대리석", "Marble"},
    {"네온", "Neon"},
}, "SmoothPlastic", function(v) API.SetWeaponMaterial(v) end)
SkinSec:AddToggle({
    Title="무기 텍스처 적용", Default=false,
    Callback=function(on) API.SetWeaponTextureEnabled(on) end,
})
dropdownFrom(SkinSec, "무기 텍스처", withNone({
    {"매트릭스", "Matrix"},
    {"푸른 공허", "BlueVoid"},
    {"클래식 파랑 흰색", "ClassicBlueWhite"},
    {"초록 검정", "GreenBlack"},
    {"흰색", "White"},
    {"파란 하늘 흰 총", "BlueSkyWhiteGuns"},
    {"물 스킨", "Water"},
    {"오로라", "Aurora"},
    {"화려한 흰색", "EpicWhite"},
    {"분홍 흰색", "PinkWhite"},
    {"파란 별", "BlueStars"},
}), "None", function(v) API.SetWeaponTexture(v) end)

local BulletSec = WeaponTab:AddSection("발사음과 탄 색상")
dropdownFrom(BulletSec, "발사음 팩", withNone({
    {"소음기 발사음", "SilencedShot"},
    {"거품 발사음", "BubbleShot"},
    {"레이저 발사음", "LaserShot"},
    {"다트건", "DartGun"},
    {"에너지 발사음", "EnergyShot"},
    {"네버루즈", "Neverlose"},
}), "None", function(v) API.SetWeaponSoundPack(v) end)
BulletSec:AddToggle({
    Title="탄 색상 변경", Default=false,
    Callback=function(on) API.SetCustomBulletColorEnabled(on) end,
})
BulletSec:AddColorPicker({
    Title="탄 색상", Default=Color3.fromRGB(255, 255, 0),
    Callback=function(c) API.SetBulletColorRGB(c) end,
})

local CarTab = addTab("차량", "car")

local carNames = { "— 없음 —" }
local selectedCar = nil
local carDrop

local function updateCarList()
    local list = API.RefreshCarList()
    carNames = (#list > 0) and list or { "— 없음 —" }
    setDropdownValues(carDrop, carNames)
    selectedCar = (carNames[1] ~= "— 없음 —") and carNames[1] or nil
end

local CarSec = CarTab:AddSection("차량 호출")
carDrop = CarSec:AddDropdown({
    Title="차량 선택", Values=carNames, Default=carNames[1],
    Callback=function(name) selectedCar = (name == "— 없음 —") and nil or name end,
})
CarSec:AddButton({
    Title="차량 목록 새로고침",
    Callback=function()
        updateCarList()
        notify("차량", "차량 목록을 새로고침했습니다.")
    end,
})
CarSec:AddButton({
    Title="선택한 차량 내 위치로 가져오기",
    Callback=function()
        if not selectedCar then return notify("차량", "선택된 차량이 없습니다.", "Error") end
        API.BringCar(selectedCar)
    end,
})
CarSec:AddButton({
    Title="선택한 차량으로 이동",
    Callback=function()
        if not selectedCar then return notify("차량", "선택된 차량이 없습니다.", "Error") end
        API.TeleportToCar(selectedCar)
    end,
})
CarSec:AddButton({
    Title="탑승 중인 차량 뒤집기",
    Callback=function() API.FlipVehicle() end,
})

local CarMod = CarTab:AddSection("차량 개조")
toggleOf(CarMod, "차량 비행", "VehicleFlyEnabled")
sliderOf(CarMod, "비행 높이", "VehicleFlyHeight", 0, 200)
toggleOf(CarMod, "차량 최고 속도 변경", "VehicleMaxSpeedEnabled")
sliderOf(CarMod, "차량 최고 속도", "VehicleMaxSpeed", 10, 500)

local EffectTab = addTab("효과", "star")

local KillSec = EffectTab:AddSection("킬 효과와 로그")
toggleOf(KillSec, "킬 화면 효과", "KillEffectEnabled")
KillSec:AddColorPicker({
    Title="킬 화면 효과 색상", Default=Settings.KillEffectColor,
    Callback=function(c) API.SetKillEffectColor(c) end,
})
sliderOf(KillSec, "킬 화면 효과 지속 시간 (초)", "KillEffectFadeDuration", 0.05, 2)
toggleOf(KillSec, "킬 로그 알림", "KillLogsEnabled")
toggleOf(KillSec, "타격 로그 알림", "HitLogsEnabled")

local SoundSec = EffectTab:AddSection("타격음과 킬 효과음")
SoundSec:AddToggle({
    Title="사용자 지정 타격음", Default=false,
    Callback=function(on) API.SetCustomHitSoundEnabled(on) end,
})
dropdownFrom(SoundSec, "타격음 선택", withNone(API.HitSoundList), "None", function(v) API.SetHitSound(v) end)
SoundSec:AddToggle({
    Title="사용자 지정 킬 효과음", Default=false,
    Callback=function(on) API.SetCustomKillSoundEnabled(on) end,
})
dropdownFrom(SoundSec, "킬 효과음 선택", withNone(API.KillSoundList), "None", function(v) API.SetKillSound(v) end)

task.spawn(function()
    local char = player.Character or player.CharacterAdded:Wait()
    char:WaitForChild("HumanoidRootPart", 5)
    API.Aura.rebuild()
    updateCarList()
end)

Window:AddSettingsTab()
notify("호시노", "준비 완료. 모델·조준·시각·무기·차량·효과를 자유롭게 조정하세요.")
