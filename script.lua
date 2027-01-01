-- Mouth moves while you talk.
-- In Blockbench: put the bottom mouth in a group called "Jaw" (inside Head),
-- with its pivot at the BACK of the jaw.

local OPEN = 22      -- how far the jaw drops, in degrees. use -22 if it goes the wrong way

local HEIGHT = 6 + 10/12  -- in feet, to the top of the head (ears and hat not counted)

vanilla_model.PLAYER:setVisible(false)
vanilla_model.CAPE:setVisible(false)
local blocks = HEIGHT * 0.3048
local scale = blocks / 1.875   -- a normal player model is 1.875 blocks tall
models.model:setScale(scale, scale, scale)
nameplate.ENTITY:setPivot(0, blocks + 0.6, 0)

local function find(part)
  if part:getName():lower() == "jaw" then return part end
  for _, child in ipairs(part:getChildren()) do
    local found = find(child)
    if found then return found end
  end
end
local jaw = find(models)

-- Blockbench saves "Right Arm" etc. with a space, which Figura doesn't move.
-- This makes those groups follow your limbs without renaming anything.
local limbs = { ["Right Arm"] = "RightArm", ["Left Arm"] = "LeftArm",
                ["Right Leg"] = "RightLeg", ["Left Leg"] = "LeftLeg" }
local function hookLimbs(part)
  local kind = limbs[part:getName()]
  if kind and #part:getChildren() > 0 then part:setParentType(kind) return end
  for _, child in ipairs(part:getChildren()) do hookLimbs(child) end
end
hookLimbs(models)

local QUIET = 800  -- mic noise quieter than this is ignored
local HOLD = 2     -- ticks the mouth keeps going after you stop (20 ticks = 1 sec)

local voice = false  -- mic is going (needs FiguraSVC)
local chatTime = 0   -- ticks left to "say" a chat message
local open, oldOpen, t = 0, 0, 0

function pings.voice(on) voice = on end
function pings.say(len) chatTime = math.min(10 + len * 2, 100) end

-- typing in chat
function events.CHAT_SEND_MESSAGE(msg)
  if msg and msg:sub(1, 1) ~= "/" then pings.say(#msg) end
  return msg
end

-- voice chat: only if you have Simple Voice Chat + FiguraSVC
if host:isHost() and client:isModLoaded("figurasvc") then
  local quiet, sent = 100, false
  function events.HOST_MICROPHONE(pcm)
    if type(pcm) == "table" then
      local peak = 0
      for i = 1, #pcm, 8 do peak = math.max(peak, math.abs(pcm[i])) end
      if peak < QUIET then return end
    end
    quiet = 0
  end
  function events.TICK()
    quiet = quiet + 1
    local on = quiet <= HOLD
    if on ~= sent then
      sent = on
      pings.voice(on)
    end
  end
end

function events.TICK()
  t = t + 1
  if chatTime > 0 then chatTime = chatTime - 1 end
  oldOpen = open
  local target = 0
  if voice or chatTime > 0 then
    target = (math.floor(t / 2) % 2 == 0) and 1 or 0.25
  end
  open = open + (target - open) * 0.6
end

-- ===== animations =====

local function named(part, name)
  if part:getName() == name then return part end
  for _, child in ipairs(part:getChildren()) do
    local found = named(child, name)
    if found then return found end
  end
end
local waist, head = named(models, "Waist"), named(models, "Head")
local rArm, lArm = named(models, "Right Arm"), named(models, "Left Arm")
local rLeg, lLeg = named(models, "Right Leg"), named(models, "Left Leg")

local act, actTime = nil, 0
local golden = false   -- true while wearing the Golden Freddy skin
local skin = 1
local slump = false    -- Golden Freddy sitting on the floor
local LENGTH = { laugh = 44, scare = 36, sleep = 100, honk = 12 }

local function sound(id, volume, pitch)
  if player:isLoaded() then sounds:playSound(id, player:getPos(), volume, pitch) end
end

function pings.act(name) act, actTime = name, 0 end
function pings.slump(on) slump = on and golden end

-- moving stands him back up
if host:isHost() then
  function events.TICK()
    if slump and player:isLoaded() and player:getVelocity():length() > 0.1 then pings.slump(false) end
  end
end

local function actionTick()
  if not act then return end
  if golden and act == "laugh" then
    -- slow, deep, far away
    if actTime % 14 == 0 then sound("minecraft:entity.witch.celebrate", 0.7, 0.5) end
  elseif golden and act == "scare" then
    if actTime == 0 then sound("minecraft:entity.enderman.stare", 1, 0.6) end
  elseif golden and act == "sleep" then
    if actTime == 0 then sound("minecraft:entity.illusioner.mirror_move", 1, 0.6) end
    if actTime == 70 then sound("minecraft:entity.enderman.teleport", 0.8, 0.5) end
  elseif act == "laugh" then
    if actTime % 9 == 0 then sound("minecraft:entity.witch.ambient", 0.8, 0.55) end
  elseif act == "scare" then
    if actTime == 0 then sound("minecraft:entity.enderman.scream", 1, 0.8) end
  elseif act == "sleep" then
    -- music box winding down, then powering back up
    local notes = { [0] = 1.41, [8] = 1.19, [17] = 1.06, [28] = 0.89, [42] = 0.71 }
    if notes[actTime] then sound("minecraft:block.note_block.chime", 1, notes[actTime]) end
    if actTime == 82 then sound("minecraft:block.piston.extend", 0.6, 1.4) end
  elseif act == "honk" then
    if actTime == 0 then sound("minecraft:entity.puffer_fish.blow_up", 1, 1.9) end
  end
  actTime = actTime + 1
  if actTime >= LENGTH[act] then act = nil end
end
function events.TICK() actionTick() end

local function turn(part, x, y, z)
  if part then part:setOffsetRot(x or 0, y or 0, z or 0) end
end

local function limb(name)
  local v = vanilla_model[name]
  return v and v:getOriginRot().x or 0
end

function events.RENDER(delta)
  local time = world.getTime(delta)
  local talk = OPEN * (oldOpen + (open - oldOpen) * delta)
  local walking = player:isLoaded() and math.min(player:getVelocity().x_z:length() * 4, 1) or 0

  -- idle: slow breathing, and every 8 seconds a robotic head twitch
  local breathe = math.sin(time * 0.07)
  local c = time % 160
  local twitch = 0
  if c < 3 then twitch = c / 3 elseif c < 16 then twitch = 1 elseif c < 22 then twitch = (22 - c) / 6 end
  local side = (math.floor(time / 160) % 2 == 0) and 1 or -1

  local hx, hz = 0, twitch * side * 11 * (1 - walking)
  local wx, wz = breathe * 0.8, math.sin(time * 0.33) * 2.5 * walking   -- walk: heavy sway
  -- stiff limbs: cancel part of the normal swing
  local ra, la = -limb("RIGHT_ARM") * 0.45, -limb("LEFT_ARM") * 0.45
  local rl, ll = -limb("RIGHT_LEG") * 0.25, -limb("LEFT_LEG") * 0.25
  local raz, laz = -breathe, breathe
  local jawOpen = talk

  if act then
    local t = actTime + delta
    local k = math.max(0, math.min(1, t / 4, (LENGTH[act] - t) / 4))  -- ease in and out
    if act == "laugh" then
      hx = hx + (16 + math.sin(t * 1.9) * 6) * k
      wx = wx + math.sin(t * 1.9) * 3 * k
      jawOpen = math.max(jawOpen, (14 + math.sin(t * 1.9) * 12) * k)
    elseif act == "scare" then
      ra, la = ra + 105 * k, la + 105 * k
      hz = hz + math.sin(t * 4.7) * 14 * k
      hx = hx + math.sin(t * 3.1) * 7 * k
      wx = wx - 14 * k
      jawOpen = math.max(jawOpen, 36 * k)
    elseif act == "sleep" then
      -- sags slowly, snaps back up at the end
      local s = math.min(1, t / 45)
      if t > 82 then s = math.max(0, 1 - (t - 82) / 4) end
      hx, hz = hx * (1 - s) - 38 * s, hz * (1 - s) + 14 * s
      wx = wx - 18 * s
      ra, la = ra + 16 * s, la + 16 * s   -- arms hang straight down
      jawOpen = jawOpen + 8 * s
    elseif act == "honk" then
      hx = hx + math.sin(math.min(1, t / 10) * math.pi) * 18
    end
  end

  -- ===== Golden Freddy moves differently: limp, crooked, not quite there =====
  local drop, headSize, visible, shake = 0, 1, true, 0
  if golden then
    -- head stays tipped over, body sags, arms hang. No robot twitch or sway.
    hx, hz = -12 + math.sin(time * 0.025) * 3, 17
    wx, wz = -7, math.sin(time * 0.02) * 2
    ra, la = -limb("RIGHT_ARM") * 0.85 + 7, -limb("LEFT_ARM") * 0.85 + 7
    raz, laz = -2, 2
    -- walking: legs barely move and he drifts along
    rl, ll = -limb("RIGHT_LEG") * 0.85, -limb("LEFT_LEG") * 0.85
    drop = (1 + math.sin(time * 0.15)) * walking
    jawOpen = math.max(talk * 0.6, 5)     -- mouth hangs a little
    -- every 6 seconds he glitches for a moment
    if time % 120 < 5 then
      local j = (math.floor(time) % 2) * 2 - 1
      hz, shake = hz + j * 14, j * 0.6
    end

    if act then
      local t = actTime + delta
      local k = math.max(0, math.min(1, t / 4, (LENGTH[act] - t) / 4))
      if act == "laugh" then          -- head rolls side to side
        hx, hz = hx + 8 * k, hz + math.sin(t * 0.45) * 30 * k
        jawOpen = math.max(jawOpen, 20 * k)
      elseif act == "scare" then      -- the giant head
        headSize = 1 + 1.6 * k
        hx, hz = -4, math.sin(t * 5.3) * 6 * k
        shake = ((math.floor(t) % 2) * 2 - 1) * 1.2 * k
        jawOpen = math.max(jawOpen, 30 * k)
        visible = not (t > 26 and math.floor(t) % 3 == 0)
      elseif act == "sleep" then      -- flickers out, then comes back
        if t < 20 then visible = math.floor(t / 2) % 2 == 0
        elseif t < 70 then visible = false
        else visible = t > 90 or math.floor(t / 2) % 2 == 1 end
      elseif act == "honk" then
        hz = hz + math.sin(math.min(1, t / 10) * math.pi) * 35
      end
    end

    if slump then     -- sat on the floor like an abandoned suit
      drop = -11
      rl, ll = 90 - limb("RIGHT_LEG"), 90 - limb("LEFT_LEG")
      ra, la = 14 - limb("RIGHT_ARM"), 14 - limb("LEFT_ARM")
      hx, hz, wx = -18, 24, -4
    end
  end

  models.model:setPos(shake, drop, 0)
  -- anyone watching in spectator mode sees your normal Minecraft skin instead
  local viewer = client.getViewer()
  local ghost = viewer ~= nil and viewer:isLoaded() and viewer:getGamemode() == "SPECTATOR"
  vanilla_model.PLAYER:setVisible(ghost)
  vanilla_model.CAPE:setVisible(ghost)
  nameplate.ENTITY:setPivot(not ghost and vec(0, blocks + 0.6, 0) or nil)
  models.model:setVisible(visible and not ghost)
  if head then head:setScale(headSize, headSize, headSize) end

  turn(waist, wx, 0, wz)
  turn(head, hx, 0, hz)
  turn(rArm, ra, 0, raz)
  turn(lArm, la, 0, laz)
  local spread = (golden and slump) and 9 or 0
  turn(rLeg, rl, 0, spread)
  turn(lLeg, ll, 0, -spread)
  if jaw then jaw:setOffsetRot(-jawOpen, 0, 0) end
end

-- ===== eyes =====
-- The irises watch the nearest player. With nobody around they glance about.
local irisR, irisL = named(models, "IrisR"), named(models, "IrisL")
local FLIP = 1     -- change to -1 if the eyes look away from people
-- the irises glow in the dark (full bright, no glow on the eye whites)
for _, iris in pairs({ irisR, irisL }) do iris:setPrimaryRenderType("EMISSIVE_SOLID") end
local lookX, lookY, oldX, oldY = 0, 0, 0, 0

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

function events.TICK()
  oldX, oldY = lookX, lookY
  if not player:isLoaded() then return end
  local eye, near, best = player:getPos() + vec(0, 1.9, 0), nil, 12
  for _, other in pairs(world.getPlayers()) do
    if other:getUUID() ~= player:getUUID() then
      local dist = (other:getPos() - player:getPos()):length()
      if dist < best then near, best = other, dist end
    end
  end
  local x, y = 0, 0
  local rot = player:getRot()
  local dyaw
  if near then
    local d = near:getPos() + vec(0, 1.6, 0) - eye
    dyaw = (math.deg(math.atan2(-d.x, d.z)) - rot.y + 180) % 360 - 180
    if math.abs(dyaw) < 100 then
      x = clamp(dyaw / 25, -1, 1)
      local pitch = math.deg(math.atan2(-d.y, math.sqrt(d.x * d.x + d.z * d.z)))
      y = clamp((rot.x - pitch) / 25, 0, 1)
    end
  else
    -- a new glance every 2.5 seconds, the same for everyone watching
    local spots = { 0, 0, 1, 0, -1, 0 }
    local n = math.floor(world.getTime() / 50)
    x = spots[(n * 7 + 3) % #spots + 1]
    y = (n % 11 == 0) and 1 or 0
  end
  if act == "scare" then x, y = (world.getTime() % 2) * 2 - 1, 0 end
  if act == "sleep" then x, y = 0, 0 end
  lookX = lookX + (x - lookX) * 0.5
  lookY = lookY + (y - lookY) * 0.5
end

function events.RENDER(delta)
  local x = (oldX + (lookX - oldX) * delta) * 0.5 * FLIP
  local y = oldY + (lookY - oldY) * delta
  if irisR then irisR:setPos(x, y, 0) end
  if irisL then irisL:setPos(x, y, 0) end
end

-- ===== loose wires (movie skin only) =====
-- Each wire is three short pieces on springs: they trail when you move,
-- lag behind head turns and arm swings, and try to keep hanging downward.
local WIRES = {   -- on = what it's attached to, front/side = don't swing into the body
  { on = "head" }, { on = "head" }, { on = "head", front = true },
  { on = "left", front = true }, { on = "left", front = true },
  { on = "right", side = 1 }, { on = "body", front = true },
}
for i, w in ipairs(WIRES) do
  w.parts = {}
  for k = 1, 3 do
    local part = named(models, "Wire" .. i .. (k > 1 and ("_" .. k) or ""))
    if part then w.parts[k] = { part = part, x = 0, z = 0, vx = 0, vz = 0, ox = 0, oz = 0 } end
  end
end

local function showWires(on)
  for _, w in ipairs(WIRES) do
    if w.parts[1] then w.parts[1].part:setVisible(on) end
  end
end
showWires(false)

local lastYaw, lastTilt = nil, {}

-- how far the thing a wire hangs from is tipped right now
local function tiltOf(on)
  local x, z = 0, 0
  local function add(part)
    local r = part and part:getOffsetRot()
    if r then x, z = x + r.x, z + r.z end
  end
  add(waist)
  if on == "head" then
    add(head)
    local v = vanilla_model.HEAD
    if v then x = x + v:getOriginRot().x end
  elseif on == "left" then
    add(lArm); x = x + limb("LEFT_ARM")
  elseif on == "right" then
    add(rArm); x = x + limb("RIGHT_ARM")
  end
  return x, z
end

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

function events.TICK()
  if skin ~= 4 or not player:isLoaded() then return end
  local vel, rot = player:getVelocity(), player:getRot()
  local yaw = math.rad(rot.y)
  local forward = -vel.x * math.sin(yaw) + vel.z * math.cos(yaw)
  local right = -vel.x * math.cos(yaw) - vel.z * math.sin(yaw)
  local turning = lastYaw and ((rot.y - lastYaw + 180) % 360 - 180) or 0
  lastYaw = rot.y
  local time = world.getTime()

  for i, w in ipairs(WIRES) do
    local tx, tz = tiltOf(w.on)
    local old = lastTilt[i] or { tx, tz }
    lastTilt[i] = { tx, tz }
    -- where the top piece wants to be
    local wantX = -forward * 130 - tx * 0.8 + math.sin(time * 0.09 + i * 2) * 3
    local wantZ = -right * 130 - turning * 0.6 - tz * 0.8 + math.sin(time * 0.07 + i) * 3
    if w.side then wantZ = wantZ - vel.y * 40 * w.side end
    -- a sudden move of the part gives the wire a kick
    local kickX, kickZ = -(tx - old[1]) * 0.35, -(tz - old[2]) * 0.35

    local above
    for k, seg in ipairs(w.parts) do
      seg.ox, seg.oz = seg.x, seg.z
      local gx = k == 1 and wantX or above.x * 0.55
      local gz = k == 1 and wantZ or above.z * 0.55
      seg.vx = (seg.vx + (gx - seg.x) * 0.14 + kickX) * 0.82
      seg.vz = (seg.vz + (gz - seg.z) * 0.14 + kickZ) * 0.82
      seg.x = clamp(seg.x + seg.vx, w.front and -6 or -55, 55)
      seg.z = clamp(seg.z + seg.vz, w.side == 1 and -8 or -55, 55)
      above = seg
    end
  end
end

function events.RENDER(delta)
  if skin ~= 4 then return end
  for _, w in ipairs(WIRES) do
    for _, seg in ipairs(w.parts) do
      seg.part:setOffsetRot(seg.ox + (seg.x - seg.ox) * delta, 0, seg.oz + (seg.z - seg.oz) * delta)
    end
  end
end

-- ===== skin swap =====
local function findTexture(word)
  for _, tex in ipairs(textures:getTextures()) do
    if tex:getName():find(word) then return tex end
  end
end
-- 1 Fredbear, 2 Golden Freddy, 3 UCN Fredbear, 4 movie Golden Freddy
local skins = { false, findTexture("Golden%-Fred"), findTexture("UCN"), findTexture("Movie") }

function pings.skin(n)
  skin = n
  golden = n == 2 or n == 4   -- both Golden Freddys move differently
  local other = named(models, "IrisL")
  if other then other:setVisible(n ~= 4) end   -- movie one has a single lit eye
  local ear = named(models, "EarBroken")
  if ear then ear:setVisible(n ~= 4) end       -- and he's lost an ear
  showWires(n == 4)
  if not golden then slump = false end
  if skins[n] then
    models.model:setPrimaryTexture("CUSTOM", skins[n])
  else
    models.model:setPrimaryTexture()   -- back to Fredbear
  end
end

-- resend now and then so people who just joined see the right one
if host:isHost() then
  local timer = 0
  function events.TICK()
    timer = timer + 1
    if timer % 200 == 0 then pings.skin(skin); pings.slump(slump) end
  end
end

-- ===== tab list face =====
-- Figura draws your face in the tab list from the "Portrait" group. It shows
-- Golden Freddy, then glitches into your real Minecraft skin for a moment.
local faceGold, faceSkin = named(models, "FaceGold"), named(models, "FaceSkin")
if faceGold and faceSkin then
  faceSkin:setPrimaryTexture("SKIN")
  faceSkin:setVisible(false)
  function events.TICK()
    local c = world.getTime() % 100          -- every 5 seconds
    local show, jitter = false, 0
    if c >= 66 then
      if c < 74 or c >= 92 then               -- breaking up
        show = (c % 3 == 0) or (c % 7 == 0)
        jitter = ((c % 2) * 2 - 1) * 0.8
      else
        show = true                           -- you
      end
    end
    faceSkin:setVisible(show)
    faceGold:setVisible(not show)
    faceSkin:setPos(jitter, 0, 0)
    faceGold:setPos(-jitter, 0, 0)
  end
end

-- ===== action wheel =====
if host:isHost() then
  local page = action_wheel:newPage()
  local function button(title, item, name)
    page:newAction():title(title):item(item):onLeftClick(function() pings.act(name) end)
  end
  button("Laugh", "minecraft:cake", "laugh")
  button("Jumpscare", "minecraft:carved_pumpkin", "scare")
  button("Power down", "minecraft:note_block", "sleep")
  button("Honk the nose", "minecraft:black_dye", "honk")
  local swap = page:newAction():title("Fredbear / Golden / UCN / Movie"):item("minecraft:golden_helmet")
  swap:onLeftClick(function() pings.skin(skin % 4 + 1) end)
  local sit = page:newAction():title("Slump (Golden Freddy only)"):item("minecraft:oak_stairs")
  sit:onLeftClick(function() pings.slump(not slump) end)
  action_wheel:setPage(page)
end

if not jaw and host:isHost() then
  print('No group called "Jaw" yet, so the mouth can\'t move.')
end
