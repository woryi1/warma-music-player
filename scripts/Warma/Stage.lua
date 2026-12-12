-- 沃玛音乐播放器：按原作网页播放器的构图与切换逻辑移植。
-- 整屏只显示原作竖版画布（1111×1932），播放控件绘制在画布内，
-- 切换歌曲时旧画面向左滑出、新画面从相反方向滑入。
-- 动画一律跟随音频播放时间；暂停时画面静止。
local UI = require("urhox-libs/UI")
local Widget = require("urhox-libs/UI/Core/Widget")
local Tracks = require("Warma.Tracks")
---@type any
local D = require("Warma.MotionData")

-- 控件热点，位置与原作 CSS 的 hotspot / stage-progress 一致。
local HIT = {
    prev = { 27.5, 73.2, 14, 7 },
    toggle = { 43, 73.2, 14, 7 },
    next = { 59.2, 73.2, 14, 7 },
}
local SEEK_RECT = { 16.5, 69.7, 67, 4 }
-- 原作热区是 1111×1932 画面里的固定尺寸，第 1 首自绘的线框图标比热区小。
local BTN_ICON_W = 0.061
-- 横向滑动切歌的阈值（画布 1932 高下的像素）
local SWIPE_MIN = 40.0

local function FormatTime(seconds)
    if not seconds or seconds ~= seconds then return "0:00" end
    local whole = math.max(0, math.floor(seconds))
    return string.format("%d:%02d", math.floor(whole / 60), whole % 60)
end

local ART = "Warma/Scene2/"
local CW, CH = 1111.0, 1932.0

-- 各场景的界面叠加图。原作第 9、11、12 首没有独立界面层（第 9 首的界面层图片为空），
-- 这些场景由画布内自绘的控件与时间码补足，不能按序号拼文件名。
local UI_OVERLAY = {
    [1] = "ui01.png", [2] = "ui02.png", [3] = "ui03.png", [4] = "ui04.png",
    [5] = "ui05.png", [6] = "ui06.png", [7] = "ui07.png", [8] = "ui08.png",
    [10] = "ui10.png",
}

local INK = {
    { 0.639, 0.388, 0.412 }, { 0.286, 0.231, 0.243 }, { 1, 1, 1 }, { 0.533, 0.404, 0.376 },
    { 0.298, 0.063, 0.110 }, { 1, 1, 1 }, { 0.224, 0.255, 0.373 }, { 0.643, 0.365, 0.380 },
    { 0.455, 0.396, 0.608 }, { 0.094, 0.024, 0.306 }, { 0.161, 0.063, 0.184 }, { 0.388, 0.176, 0.204 },
}

-- 第 2 首：四条头发各自绕自己的 pivot 旋转。
local secondRotations = {
    { key = "second_braid_r", pivot = { 46, 38 }, deg = { -1.5, .5, 2, 1.5, 0, -3.5, -4, -4, -4, -2.5, -1.5 } },
    { key = "second_braid_l", pivot = { 35, 42 }, deg = { -.5, 1, 1, .5, -.5, -1, -2.5, -3, -2.5, -1.5, -.5 } },
    { key = "second_side", pivot = { 48, 37 }, deg = { 1.5, 2, 3, 3, 2, -.5, -1.5, -1.5, 0, 1.5, 1.5 } },
    { key = "second_bangs", pivot = { 43, 29 }, deg = { 2, 2.5, 2, 1, -.5, -2, -2.5, -3, -1.5, 0, 2 } },
}

-- 第 3 首：行星与三颗星各自绕 pivot 小幅晃动；人物无 pivot（整幅中心）。
local thirdPivots = {
    planet = { 26.27, 57.85 }, star1 = { 24.46, 32.23 }, star2 = { 34.96, 47.31 }, star3 = { 81.16, 58.88 },
}

-- 第 6 首起：进度点起点与时间码起始秒数（原作 remainingConfig）。
local remainingConfig = {
    [6] = { start = 73, color = { 1, 1, 1 }, dot = 40.0 },
    [7] = { start = 82, color = { 0.204, 0.251, 0.322 }, dot = 40.0 },
    [8] = { start = 69, color = { 0.643, 0.365, 0.380 }, dot = 32.0 },
    [9] = { start = 111, color = { 0.455, 0.396, 0.608 }, dot = 44.0 },
    [10] = { start = 84, color = { 0.094, 0.024, 0.306 }, dot = 39.0 },
    [11] = { start = 83, color = { 0.161, 0.063, 0.184 }, dot = 39.3 },
    [12] = { start = 48, color = { 0.388, 0.176, 0.204 }, dot = 35.0 },
}
-- 第 11 首对话框绕尾巴旋转的三个支点。
local bubbleOrigins = { { 65, 35.7 }, { 82.1, 45.4 }, { 65.1, 54.5 } }

local secondWords = {
    { x = 18.3, y = 12.86, alpha = .93, fade = 1.52 },
    { x = 68.8, y = 20.35, alpha = 1.22, fade = 1.52 },
    { x = 18.5, y = 29.44, alpha = 2.70, fade = 1.50, appear = .48, rise = .50 },
    { x = 66.85, y = 27.06, alpha = 1.80, fade = 1.17, appear = .68, rise = .16 },
    -- 每句话的水平位置（字图宽 16.3% 画布）；原作只在第二帧把 left 写成 spec.x，
    -- 第四句的 x 未被覆盖，保持 CSS 初始的 inset 位置。
}

local function Between(value, a, b)
    return math.max(0, math.min(1, (value - a) / (b - a)))
end

local function InterpKeys(t, keys)
    if t <= keys[1][1] then return keys[1][2] end
    for i = 2, #keys do
        if t <= keys[i][1] then
            local a, x = keys[i - 1][1], keys[i - 1][2]
            local b, y = keys[i][1], keys[i][2]
            return x + (y - x) * (t - a) / (b - a)
        end
    end
    return keys[#keys][2]
end

local function Fitted(p, time)
    local c = p.coef
    if not p.period then return c[1] end
    local phase = 2 * math.pi * time / p.period
    return c[1] + c[2] * math.sin(phase) + c[3] * math.cos(phase)
end

-- 尺寸、旋转与位移的仿射变换：pivot 以画布像素坐标给出，rot 为 CSS 顺时针角度。
local function DrawAffine(nvg, image, w, h, x, y, pivotX, pivotY, rot, sx, sy, tx, ty)
    nvgSave(nvg)
    nvgTranslate(nvg, pivotX + tx, pivotY + ty)
    nvgRotate(nvg, math.rad(rot))
    nvgScale(nvg, sx, sy)
    nvgTranslate(nvg, -pivotX, -pivotY)
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, w, h)
    nvgFillPaint(nvg, nvgImagePattern(nvg, x, y, w, h, 0, image, 1.0))
    nvgFill(nvg)
    nvgRestore(nvg)
end

local Stage = UI.Widget:Extend("WarmaPlayerStage")

---@param props table
function Stage:Init(props)
    props = props or {}
    props.pointerEvents = "auto"
    Widget.Init(self, props)
    self.getter_ = props.getter
    self.onAction_ = props.onAction
    self.onSeek_ = props.onSeek
    self.dragging_ = false
    self.ratio_ = 0.0
    self.images_ = {}
    self.index_ = 1
    self.time_ = 0.0
    self.playing_ = false
    self.switch_ = 1.0
    self.direction_ = 1
    self.prevIndex_ = 1
    self.prevTime_ = 0.0
    -- 点击/滑动判定：按下时间、起点、是否已拖动、已锁定的打击目标
    self.pressStart_ = 0.0
    self.pressX_ = 0.0
    self.pressY_ = 0.0
    self.pressHit_ = nil
    self.pressing_ = false
    self.moved_ = false
    self.clock_ = 0.0
    self.position_ = 0.0
    self.duration_ = 0.0
    self.needsTotal_ = true
end

---@param name string
---@return integer
function Stage:Image(name)
    if not name then return -1 end
    local image = self.images_[name]
    if image == nil then
        image = nvgCreateImage(UI.GetNVGContext(), ART .. name, 0)
        self.images_[name] = image
    end
    return image
end

-- 整幅图层按原图宽高比填充画布。
---@param nvg NVGContextWrapper
---@param name string
---@param x number
---@param y number
---@param w number
---@param h number
function Stage:ImgCover(nvg, name, x, y, w, h)
    local image = self:Image(name)
    if image < 0 then return end
    local iw, ih = nvgImageSize(nvg, image)
    if iw <= 0 or ih <= 0 then return end
    local cover = math.max(w / iw, h / ih)
    local cw, ch = iw * cover, ih * cover
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, w, h)
    nvgFillPaint(nvg, nvgImagePattern(nvg, x + (w - cw) * 0.5, y + (h - ch) * 0.5,
        cw, ch, 0, image, 1.0))
    nvgFill(nvg)
end

---@param name string
---@param x number
---@param y number
---@param w number
---@param h number
---@param alpha number
function Stage:Img(nvg, name, x, y, w, h, alpha)
    local image = self:Image(name)
    if image < 0 then return end
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, w, h)
    nvgFillPaint(nvg, nvgImagePattern(nvg, x, y, w, h, 0, image, alpha or 1.0))
    nvgFill(nvg)
end

---@param nvg NVGContextWrapper
---@param image integer
---@param w number
---@param h number
---@param x number
---@param y number
---@param rot number
---@param sx number
---@param sy number
---@param px number
---@param py number
---@param tx? number
---@param ty? number
function Stage:Sprite(nvg, image, w, h, x, y, rot, sx, sy, px, py, tx, ty)
    if image < 0 or w <= 0 or h <= 0 then return end
    DrawAffine(nvg, image, w, h, x, y, px, py, rot, sx, sy, tx or 0, ty or 0)
end

---@param nvg NVGContextWrapper
---@param image integer
---@param x number
---@param y number
---@param w number
---@param h number
---@param rot number
---@param sx number
---@param sy number
---@param tx number
---@param ty number
---@param px number
---@param py number
function Stage:Transformed(nvg, image, x, y, w, h, rot, sx, sy, tx, ty, px, py)
    if image < 0 then return end
    DrawAffine(nvg, image, w, h, x, y, px, py, rot, sx, sy, tx, ty)
end

-- 场景 8 的主体与头发矩阵合成（原作 scene8-motion.js 的移植，参考画布 552×968）。
local function MatMul(a, b)
    return {
        a[1] * b[1] + a[2] * b[4], a[1] * b[2] + a[2] * b[5], a[1] * b[3] + a[2] * b[6] + a[3],
        a[4] * b[1] + a[5] * b[4], a[4] * b[2] + a[5] * b[5], a[4] * b[3] + a[5] * b[6] + a[6],
    }
end

---@param name string
---@param t number
---@return number[]
function Stage:EighthMatrix(name, t)
    ---@type table
    local data = D.eight
    local phase = (((t - data.pulseReset) / data.pulsePeriod) % 1 + 1) % 1
    local pulse = 0.5 * (1 - math.cos(math.pi * phase))
    ---@type number[]
    local body = { 0.0, 0.0, 0.0, 0.0, 0.0, 0.0 }
    for i = 1, 6 do body[i] = data.body[1][i] + data.body[2][i] * pulse end
    if name == "沃玛" then return body end
    local cfg = data.layers[name]
    local angle = 2 * math.pi * t / cfg.period
    ---@type number[]
    local basis = { 1.0 }
    for k = 1, cfg.harmonics do
        basis[#basis + 1] = math.sin(k * angle)
        basis[#basis + 1] = math.cos(k * angle)
    end
    ---@type number[]
    local local_ = { 0.0, 0.0, 0.0, 0.0, 0.0, 0.0 }
    for i = 1, 6 do
        local sum = 0.0
        for k, x in ipairs(basis) do sum = sum + x * cfg.coef[k][i] end
        local_[i] = sum
    end
    return MatMul(body, local_)
end

-- 场景 8：按精灵框画裁切图，矩阵换算到 1111×1932 画布。
---@param nvg NVGContextWrapper
---@param name string
---@param imageName string
---@param box number[]
---@param t number
function Stage:PaintEighthSprite(nvg, name, imageName, box, t)
    local img = self:Image(imageName)
    if img < 0 or not box then return end
    local f = self:EighthMatrix(name, t)
    local sx, sy = CW / 552.0, CH / 968.0
    local a, b, c, d = f[1], f[4] * sy / sx, f[2] * sx / sy, f[5]
    local x, y, w, h = box[1], box[2], box[3], box[4]
    local dx = (a - 1) * x + c * y + f[3] * sx
    local dy = b * x + (d - 1) * y + f[6] * sy
    -- CSS 以元素原点为变换原点：先平移，再套矩阵。
    nvgSave(nvg)
    nvgTranslate(nvg, x + dx, y + dy)
    nvgTransform(nvg, a, b, c, d, 0, 0)
    nvgBeginPath(nvg)
    nvgRect(nvg, 0, 0, w, h)
    nvgFillPaint(nvg, nvgImagePattern(nvg, 0, 0, w, h, 0, img, 1.0))
    nvgFill(nvg)
    nvgRestore(nvg)
end


-- 仅绘制场景背景（切换动画里背景不横向滑动，而是淡入淡出）。
---@param nvg NVGContextWrapper
---@param index integer
---@param time number
function Stage:PaintBackground(nvg, index, time)
    if index == 9 then
        -- 第 9 首背景就是 9.背景.jpg（1111×1932），原作未做平移，整幅铺满。
        self:Img(nvg, "ninth_bg.jpg", 0, 0, CW, CH)
    elseif index == 10 then
        -- 原作 translateX(-time*8/165*100%)，百分比基于元素自身宽度（165% 画布宽）。
        local wide, tall = CW * 1.65, CH * 1.15
        local pan = (time * 8 / 165) * wide
        nvgSave(nvg)
        nvgTranslate(nvg, -CW * 0.05 - pan, -CH * 0.075)
        self:Img(nvg, "tenth_bg.jpg", 0, 0, wide, tall)
        nvgRestore(nvg)
    else
        self:ImgCover(nvg, string.format("bg%02d.png", index), 0, 0, CW, CH)
    end
end

-- 第 1 首：底部角色与蜘蛛随节拍做竖向挤压。
---@param nvg NVGContextWrapper
---@param time number
---@param entry number
function Stage:PaintFirst(nvg, time, entry, skipBg)
    if not skipBg then self:ImgCover(nvg, "bg01.png", 0, 0, CW, CH) end
    local phase = (time % 0.45) / 0.45
    local squash = math.max(0, math.min(1, 1 - phase / 0.87))
    nvgSave(nvg)
    nvgTranslate(nvg, entry, 0)
    self:Sprite(nvg, self:Image("first_char.png"), CW, CH, 0, 0, 0, 1.0, 1.0 - 0.022 * squash,
        CW * 0.5, CH * 0.619)
    self:Sprite(nvg, self:Image("first_spider.png"), CW, CH, 0, 0, 0, 1.0, 1.0 + 0.06 * squash,
        CW * 0.243, CH * 0.240)
    nvgRestore(nvg)
    -- 界面层由 PaintInterface 在切换动画结束后单独静态绘制（原作 scene-overlay 不参与滑动）。
end

-- 第 2 首：身体不动，头与四条头发各自旋转并共享纵向呼吸；文字向上飘。
---@param nvg NVGContextWrapper
---@param time number
---@param entry number
function Stage:PaintSecond(nvg, time, entry, skipBg)
    if not skipBg then self:ImgCover(nvg, "bg02.png", 0, 0, CW, CH) end
    local phase = (time % 0.5) / 0.5
    local squash = math.max(0, math.min(1, 1 - phase / 0.9))
    local pivotX, pivotY = CW * 0.5, CH * 0.619
    local sy = 1.0 - 0.022 * squash
    nvgSave(nvg)
    nvgTranslate(nvg, entry, 0)
    self:Sprite(nvg, self:Image("second_body.png"), CW, CH, 0, 0, 0, 1.0, sy, pivotX, pivotY)
    for _, r in ipairs(secondRotations) do
        local frames = r.deg
        local pos = (time % 1.0) * (#frames - 1)
        local lo = math.floor(pos) + 1
        local hi = math.min(#frames, lo + 1)
        local frac = pos - (lo - 1)
        local deg = frames[lo] + (frames[hi] - frames[lo]) * frac
        local img = self:Image(r.key .. ".png")
        local px, py = CW * r.pivot[1] / 100, CH * r.pivot[2] / 100
        DrawAffine(nvg, img, CW, CH, 0, 0, px, py, deg, 1.0, sy, 0, 0)
    end
    self:Sprite(nvg, self:Image("second_head.png"), CW, CH, 0, 0, 0, 1.0, sy, pivotX, pivotY)
    nvgRestore(nvg)
    local wordPhase = time % 1.7833
    local image = self:Image("really.png")
    for _, w in ipairs(secondWords) do
        if image >= 0 then
            local ww = CW * 0.163
            local wh = ww * 40.0 / 141.0
            local alpha = math.max(0, math.min(1, w.alpha - w.fade * wordPhase,
                w.appear and (wordPhase - w.appear) / w.rise or 1))
            -- 原作 translateY(${phase*25*1932/1111}cqw)：cqw 为画布宽的 1%，换算成画布像素要乘 CW/100。
            local yy = CH * w.y / 100 + wordPhase * 25.0 * CH / CW * (CW / 100)
            nvgGlobalAlpha(nvg, alpha)
            nvgBeginPath(nvg)
            nvgRect(nvg, CW * w.x / 100, yy, ww, wh)
            nvgFillPaint(nvg, nvgImagePattern(nvg, CW * w.x / 100, yy, ww, wh, 0, image, 1.0))
            nvgFill(nvg)
            nvgGlobalAlpha(nvg, 1.0)
        end
    end
end

-- 第 3 首：人物无 pivot，行星与星星绕各自支点位移/旋转；界面层镜像叠加。
---@param nvg NVGContextWrapper
---@param time number
---@param entry number
function Stage:PaintThird(nvg, time, entry, skipBg)
    if not skipBg then self:ImgCover(nvg, "bg03.png", 0, 0, CW, CH) end
    nvgSave(nvg)
    nvgTranslate(nvg, entry, 0)
    -- 原作 .third-components 只显示画布上部 62.3%（clip-path: inset(0 0 37.7% 0)），
    -- 底部留给界面层里的进度条/时间码。
    nvgSave(nvg)
    nvgIntersectScissor(nvg, 0, 0, CW, CH * (1 - 0.377))
    -- 原作 sample = clamp(Math.round((time-.45)*10), 0, 46)，0 基共 47 帧；Lua 下标 +1。
    local sample = math.max(0, math.min(46, math.floor((time - .45) * 10 + 0.5))) + 1
    ---@type table<string, number[][]>
    local third = D.third
    local names = { "person", "planet", "star1", "star2", "star3" }
    for _, name in ipairs(names) do
        local values = third[name]
        local v = values[math.min(#values, math.max(1, sample))]
        if v then
            local key = "third_" .. name .. ".png"
            local img = self:Image(key)
            local angle, dx, dy = 0, 0, 0
            if name == "person" then
                dx, dy = v[1], v[2]
            else
                angle = math.max(-6, math.min(6, -v[1]))
                dx, dy = v[2], v[3]
            end
            if img >= 0 then
                local pivot = thirdPivots[name]
                local px, py = CW * 0.5, CH * 0.5
                if pivot then px, py = CW * pivot[1] / 100, CH * pivot[2] / 100 end
                DrawAffine(nvg, img, CW, CH, 0, 0, px, py, angle, 1, 1,
                    dx / 552 * CW, dy / 968 * CH)
            end
        end
    end
    nvgRestore(nvg)
    -- 原作 portraitInsetSource(scene===3) 只用于第 4 首（0 基 3），第 3 首没有 portrait 层。
    -- 这里不再给第 3 首叠加 portrait04，以免把属于焦糖星的贴图带进行星环画面。
    -- 界面层由 PaintInterface 统一静态绘制（第 3 首总时长挖空也在这里处理）。
    nvgRestore(nvg)
end

-- 第 4 首：整幅画面水平镜像，头发与辫子做正弦摆动。
---@param nvg NVGContextWrapper
---@param time number
---@param entry number
function Stage:PaintFourth(nvg, time, entry, skipBg)
    -- 原作 .stage-art.mirrored 作用于整张画面（含背景与界面层）。
    nvgSave(nvg)
    nvgTranslate(nvg, CW, 0)
    nvgScale(nvg, -1, 1)
    if not skipBg then self:ImgCover(nvg, "bg04.png", 0, 0, CW, CH) end
    nvgTranslate(nvg, entry, 0)
    local f = D.fourth or {}
    -- 原作 groupSceneLayers 先 append portraitInsetSource(3)=4-portrait 到 .scene-portrait，
    -- 它处在肖像层最底部；随后才是 麻花辫 → 沃玛 → 头发。界面层最后靠 PaintInterface 静态绘制。
    self:Img(nvg, "portrait04.png", 0, 0, CW, CH)
    local box = f.braidBox or { 112, 673, 887, 313 }
    local bx, by, bw, bh = box[1], box[2], box[3], box[4]
    local p = 2 * math.pi * time / 2.565
    local brot = -(-.0325 + 3.8298 * math.sin(p) - .0401 * math.cos(p))
    -- 原作 transform-origin 以裁切图层为基准：(pivot*1111-x)/w、(pivot*1932-y)/h。
    local bdx = (-.0578 + 3.1731 * math.sin(p) + .1076 * math.cos(p)) / 552 * CW
    DrawAffine(nvg, self:Image("fourth_braid.png"), bw, bh, bx, by,
        bx + bw * .5, by + bh * .528, brot, 1, 1, bdx, 0)
    self:ImgCover(nvg, "fourth_char.png", 0, 0, CW, CH)
    local hb = f.hairBox or { 340, 440, 431, 400 }
    local q = 2 * math.pi * time / 2.29
    local hrot = -(-.4555 + 1.5998 * math.sin(q) + .0431 * math.cos(q))
    local hx = (-.369 + 1.8957 * math.sin(q) + .2341 * math.cos(q)) / 552 * CW
    local hy = (.0216 + .0042 * math.sin(q) + .0392 * math.cos(q)) / 968 * CH
    DrawAffine(nvg, self:Image("fourth_hair.png"), hb[3], hb[4], hb[1], hb[2],
        hb[1] + hb[3] * .5, hb[2] + hb[4] * .5465, hrot, 1, 1, hx, hy)
    nvgRestore(nvg)
end

-- 第 5 首：角色摇晃、甜甜圈随节奏压缩。
---@param nvg NVGContextWrapper
---@param time number
---@param entry number
function Stage:PaintFifth(nvg, time, entry, skipBg)
    if not skipBg then self:ImgCover(nvg, "bg05.png", 0, 0, CW, CH) end
    local t = time
    while t > 4.85 do t = t - 1 end
    -- 原作 sample 为 0..44 的 0 基下标：lo=floor(sample)、hi=min(44, lo+1)。
    -- Lua 数组 1 基，故整体 +1：lo=floor(sample)+1、hi=min(45, lo+1)。
    local sample = math.max(0, math.min(44, (t - .45) * 10))
    local lo = math.floor(sample) + 1
    local hi = math.min(45, lo + 1)
    local frac = sample - math.floor(sample)
    ---@type table<string, number[][]>
    local fifth = D.fifth
    local pa, pb = fifth.person[lo], fifth.person[hi]
    local da, db = fifth.donut[lo], fifth.donut[hi]
    ---@param a any
    ---@param b any
    ---@param i integer
    ---@return number
    local function Mix(a, b, i) return a[i] + (b[i] - a[i]) * frac end
    nvgSave(nvg)
    nvgTranslate(nvg, entry, 0)
    -- 原作 rotate(-mix(0))。
    DrawAffine(nvg, self:Image("fifth_char.png"), CW, CH, 0, 0, CW * 0.3714, CH * 0.6198,
        -Mix(pa, pb, 1), 1, Mix(pa, pb, 2), Mix(pa, pb, 3) / 552 * CW, Mix(pa, pb, 4) / 968 * CH)
    DrawAffine(nvg, self:Image("fifth_donut.png"), CW, CH, 0, 0, CW * 0.6703, CH * 0.6198,
        0, 1, Mix(da, db, 1), Mix(da, db, 2) / 552 * CW, Mix(da, db, 3) / 968 * CH)
    nvgRestore(nvg)
end

-- 第 6 首及之后：背景 + 拟合曲线驱动的角色层。
---@param nvg NVGContextWrapper
---@param index integer
---@param time number
---@param entry number
function Stage:Remaining(nvg, index, time, entry, skipBg)
    if skipBg then
        -- 背景已由 PaintBackground 单独绘制。
    elseif index == 9 then
        self:Img(nvg, "ninth_bg.jpg", 0, 0, CW, CH)
    elseif index == 10 then
        -- 原作 .remaining-pan-background：fill 165%×115%，left -5% / top -7.5%，
        -- translateX 的百分比基于元素自身宽度。
        local wide, tall = CW * 1.65, CH * 1.15
        local pan = (time * 8 / 165) * wide
        nvgSave(nvg)
        nvgTranslate(nvg, -CW * 0.05 - pan, -CH * 0.075)
        self:Img(nvg, "tenth_bg.jpg", 0, 0, wide, tall)
        nvgRestore(nvg)
    else
        self:ImgCover(nvg, string.format("bg%02d.png", index), 0, 0, CW, CH)
    end

    local spriteKey = {
        [6] = { ["沃玛"] = "sixth_char.png", ["星球"] = "sixth_planet.png" },
        [7] = { ["沃玛"] = "seventh_char.png" },
        [9] = { ["沃玛"] = "ninth_char.png", ["头发"] = "ninth_hair.png" },
        [10] = { ["忆雨"] = "tenth_char.png" },
        [11] = { ["沃玛"] = "eleventh_char.png" },
        [12] = { ["沃玛"] = "twelfth_char.png", ["呆毛"] = "twelfth_tuft.png" },
    }

    nvgSave(nvg)
    nvgTranslate(nvg, entry, 0)

    if index == 9 then
        -- 第 9 首：先人物与头发（共用呼吸缩放），再把三层海浪盖在前面。
        local sy = .98720131 - .00844065 * math.sin(2 * math.pi * time / 1.701)
            + .00161205 * math.cos(2 * math.pi * time / 1.701)
        local wave = 2 * math.pi * time
        local angle = -.20902376 - 1.07931726 * math.sin(wave / 1.49) - .21788754 * math.cos(wave / 1.49)
        local hx = .06553798 - 1.00526404 * math.sin(wave / 1.535) - .586257 * math.cos(wave / 1.535)
        local hy = -.24125467 - .38470031 * math.sin(wave / 1.415) - .00693061 * math.cos(wave / 1.415)
        -- 原作 applyScene9Fix：角色与头发共用一个 scaleY 组容器（transform-origin 50% 61.98%），
        -- 头发再在自己的原点 48.37% 35.43% 上做附加位移与旋转，不能重复乘 sy。
        nvgSave(nvg)
        nvgTranslate(nvg, CW * 0.5, CH * 0.6198)
        nvgScale(nvg, 1, sy)
        nvgTranslate(nvg, -CW * 0.5, -CH * 0.6198)
        self:Img(nvg, "ninth_char.png", 0, 0, CW, CH)
        -- 原作 hair transform 里是 rotate(-angle)，angle 本身带负号。
        self:Transformed(nvg, self:Image("ninth_hair.png"), 0, 0, CW, CH, -angle, 1, 1,
            hx / 276 * CW, hy / 484 * CH, CW * 0.4837, CH * 0.3543)
        nvgRestore(nvg)
        for i, key in ipairs({ "ninth_wave_back.png", "ninth_wave_mid.png", "ninth_wave_front.png" }) do
            local dy = InterpKeys(time - (i - 1) * .18,
                { { 0, 70 }, { 4.12, 70 }, { 4.35, 17.6 }, { 4.55, 9.5 }, { 4.75, 5 },
                  { 5.15, .6 }, { 5.35, 0 }, { 6.65, 8 } })
            nvgSave(nvg)
            nvgTranslate(nvg, 0, dy / 100 * CH)
            self:ImgCover(nvg, key, 0, 0, CW, CH)
            nvgRestore(nvg)
        end
    else
        ---@type table<string, table>
        local remaining = D.remaining
        local scene = remaining[tostring(index)]
        if scene then
            for name, motion in pairs(scene) do
                local key = spriteKey[index] and spriteKey[index][name]
                local img = key and self:Image(key) or -1
                if img >= 0 then
                    local angle = Fitted(motion.params[1], time)
                    local sy = Fitted(motion.params[2], time)
                    local x = Fitted(motion.params[3], time)
                    local y = Fitted(motion.params[4], time)
                    ---@type table<string, number[]>
                    local pulses = D.pulse
                    local pulse = pulses[tostring(index)]
                    if name == "沃玛" and pulse then
                        local phase = (((time - pulse[2]) / pulse[1]) % 1 + 1) % 1
                        sy = math.max(.96, math.min(1.01, pulse[3] + pulse[4] * phase))
                        angle, x, y = 0, 0, 0
                    end
                    if index == 6 and name == "星球" then
                        -- 原作 scene===6 && name==='星球'：angle=0, sy=1, y=0（保留 x）。
                        angle, sy, y = 0, 1, 0
                    end
                    local px, py = CW * 0.5, CH * 0.6198
                    if motion.pivot then px, py = CW * motion.pivot[1] / 100, CH * motion.pivot[2] / 100 end
                    -- 原作 setupRemainingLayer：有脉动的沃玛把原点强制设为 50% 61.98%。
                    if name == "沃玛" and pulse then px, py = CW * 0.5, CH * 0.6198 end
                    -- 第 7 首（她追逐月光）由 PaintSeven 负责窗口裁切，这里不重复。
                    DrawAffine(nvg, img, CW, CH, 0, 0, px, py, -angle, 1, sy,
                        x / 276 * CW, y / 484 * CH)
                end
            end
        end
    end

    if index == 11 then
        -- 心跳叮叮咚：三个对话框按原作节拍依次弹出。
        local firstRise = Between(time, 2.2, 2.5)
        local secondRise = Between(time, 4.12, 4.42)
        local function Bubble(name, entryTime, offset, dir, origin)
            local img = self:Image(name)
            if img < 0 then return end
            local progress = Between(time, entryTime, entryTime + .36)
            local spring = (1 - progress) ^ 3 * math.cos(progress * 3 * math.pi)
            local reveal = (entryTime == 0) and 1 or Between(time, entryTime, entryTime + .20)
            -- CSS transform-origin 语义：T(o) · translateY(offset) · rotate(deg) · T(-o)。
            local ox, oy = CW * origin[1] / 100, CH * origin[2] / 100
            nvgSave(nvg)
            nvgGlobalAlpha(nvg, 1 - (1 - reveal) ^ 2)
            nvgTranslate(nvg, ox, oy)
            nvgTranslate(nvg, 0, offset / 100 * CH)
            nvgRotate(nvg, math.rad(22 * dir * spring))
            nvgTranslate(nvg, -ox, -oy)
            nvgBeginPath(nvg)
            nvgRect(nvg, 0, 0, CW, CH)
            nvgFillPaint(nvg, nvgImagePattern(nvg, 0, 0, CW, CH, 0, img, 1.0))
            nvgFill(nvg)
            nvgRestore(nvg)
        end
        Bubble("bubble3.png", 0, -9.1 * firstRise - 9.7 * secondRise, 1, bubbleOrigins[3])
        Bubble("bubble2.png", 2.35, 9.1 * (1 - secondRise), -1, bubbleOrigins[2])
        Bubble("bubble1.png", 4.28, 18.8, 1, bubbleOrigins[1])
    end

    nvgRestore(nvg)
end

-- 第 7 首：角色在窗口裁切里上下浮动。
---@param nvg NVGContextWrapper
---@param time number
---@param entry number
function Stage:PaintSeven(nvg, time, entry, skipBg)
    if not skipBg then self:ImgCover(nvg, "bg07.png", 0, 0, CW, CH) end
    -- 原作：人物按拟合位移浮动，经 .remaining-window 的 clip-path 裁进窗口；
    -- 窗口图（7.窗口）叠在裁切层之上，只保留窗框。portrait07 是窗口内的静态底图，
    -- 先铺一层，人物再在上面动，避免窗口里只剩暗色背景。
    local bob = (0.39018 + 0.00414 * math.sin(2 * math.pi * time / 1.525)
        - 0.60291 * math.cos(2 * math.pi * time / 1.525)) / 484 * CH
    nvgSave(nvg)
    nvgIntersectScissor(nvg, CW * .17, CH * .2375,
        CW * (1 - 0.17 - 0.163), CH * (1 - 0.2375 - 0.378))
    -- 窗口内底部参考图：只在人物没盖住的地方露出来。
    self:Img(nvg, "portrait07.png", 0, 0, CW, CH)
    self:Sprite(nvg, self:Image("seventh_char.png"), CW, CH, 0, 0, 0, 1, 1,
        CW * 0.5, CH * 0.62, entry, bob)
    nvgRestore(nvg)
    self:Img(nvg, "seventh_window.png", 0, 0, CW, CH)
end

-- 第 8 首：七块裁切精灵与金色太阳共用同一呼吸节拍。
---@param nvg NVGContextWrapper
---@param time number
---@param entry number
function Stage:PaintEight(nvg, time, entry, skipBg)
    if not skipBg then self:ImgCover(nvg, "bg08.png", 0, 0, CW, CH) end
    local data = D.eight
    local sun = data.sun
    local phase = (((time - sun.reset) / sun.period) % 1 + 1) % 1
    local f = .5 * (1 + math.cos(math.pi * phase))
    local dw = sun.minDiameters[1] + sun.rangeDiameters[1] * f
    local dh = sun.minDiameters[2] + sun.rangeDiameters[2] * f
    nvgBeginPath(nvg)
    nvgEllipse(nvg, sun.center[1] / 552 * CW, sun.center[2] / 968 * CH,
        dw / 552 * CW * 0.5, dh / 968 * CH * 0.5)
    nvgFillColor(nvg, nvgRGBA(242, 178, 67, 255))
    nvgFill(nvg)
    nvgSave(nvg)
    nvgTranslate(nvg, entry, 0)
    ---@type table<string, { src: string, box: number[] }>
    local sprites = data.sprites
    local imageOf = {
        沃玛 = "eighth_layer1.png", 麻花辫 = "eighth_layer0.png",
        左侧发 = "eighth_layer2.png", 右侧发 = "eighth_layer3.png",
        前发 = "eighth_layer4.png", 刘海 = "eighth_layer5.png", 呆毛 = "eighth_layer6.png",
    }
    for name, sprite in pairs(sprites) do
        self:PaintEighthSprite(nvg, name, imageOf[name], sprite.box, time)
    end
    nvgRestore(nvg)
end

-- 切换到新场景时的横向滑入已在 Render 的过渡段完成；稳定态不再做逐场景入场位移，
-- 否则会在每一帧重放并随暂停冻结。这里只保留占位，调用方统一传 0。

-- 预加载本场景要用的图片句柄（首帧缓存前先创建，避免开场出现空白）。
local loaded_ = false

---@param index integer
function Stage:Prepare(index)
    local names = {
        "bg01.png", "first_char.png", "first_spider.png", "ui01.png",
        "bg02.png", "second_body.png", "second_head.png", "second_braid_r.png",
        "second_braid_l.png", "second_side.png", "second_bangs.png", "really.png", "ui02.png",
        "bg03.png", "third_person.png", "third_planet.png", "third_star1.png",
        "third_star2.png", "third_star3.png", "ui03.png",
        "bg04.png", "fourth_char.png", "fourth_braid.png", "fourth_hair.png", "ui04.png",
        "bg05.png", "fifth_char.png", "fifth_donut.png", "ui05.png",
        "bg06.png", "sixth_char.png", "sixth_planet.png", "ui06.png",
        "bg07.png", "seventh_char.png", "seventh_window.png", "portrait07.png", "ui07.png",
        "bg08.png", "eighth_layer0.png", "eighth_layer1.png", "eighth_layer2.png",
        "eighth_layer3.png", "eighth_layer4.png", "eighth_layer5.png", "eighth_layer6.png", "ui08.png",
        "ninth_bg.jpg", "ninth_wave_back.png", "ninth_wave_mid.png", "ninth_wave_front.png",
        "ninth_char.png", "ninth_hair.png",
        "tenth_bg.jpg", "tenth_char.png", "ui10.png",
        "bg11.png", "eleventh_char.png", "bubble1.png", "bubble2.png", "bubble3.png",
        "bg12.png", "twelfth_char.png", "twelfth_tuft.png",
    }
    if loaded_ then return end
    loaded_ = true
    for _, name in ipairs(names) do self:Image(name) end
end

-- 场景按索引分发（第 1 首起）。entry 为切换入场位移（画布像素，正为从右侧滑入）。
---@param nvg NVGContextWrapper
---@param index integer
---@param time number
---@param entry number
function Stage:Paint(nvg, index, time, entry, skipBg)
    if index == 1 then
        self:PaintFirst(nvg, time, entry, skipBg)
    elseif index == 2 then
        self:PaintSecond(nvg, time, entry, skipBg)
    elseif index == 3 then
        self:PaintThird(nvg, time, entry, skipBg)
    elseif index == 4 then
        self:PaintFourth(nvg, time, entry, skipBg)
    elseif index == 5 then
        self:PaintFifth(nvg, time, entry, skipBg)
    elseif index == 6 then
        self:Remaining(nvg, 6, time, entry, skipBg)
    elseif index == 7 then
        self:PaintSeven(nvg, time, entry, skipBg)
    elseif index == 8 then
        self:PaintEight(nvg, time, entry, skipBg)
    else
        self:Remaining(nvg, index, time, entry, skipBg)
    end
end

-- 界面叠加层（图标、进度条、总时长）：原作 scene-overlay 固定不滑动，
-- 切换时旧界面直接移除、新界面立刻换上。这里统一静态绘制，避免跟人物层一起滑动。
-- 第 3 首界面图里的总时长被挖空，需用三段裁切还原多边形，再自绘时间码。
--@param nvg NVGContextWrapper
--@param index integer
function Stage:PaintInterface(nvg, index)
    if index == 3 then
        local cuts = {
            { 0, 0, CW * 0.77, CH },
            { CW * 0.77, 0, CW * 0.23, CH * 0.7225 },
            { CW * 0.77, CH * 0.743, CW * 0.23, CH * (1 - 0.743) },
        }
        for _, r in ipairs(cuts) do
            nvgSave(nvg)
            nvgIntersectScissor(nvg, r[1], r[2], r[3], r[4])
            self:Img(nvg, "ui03.png", 0, 0, CW, CH)
            nvgRestore(nvg)
        end
        return
    end
    local image = UI_OVERLAY[index]
    if image then self:Img(nvg, image, 0, 0, CW, CH) end
end

---@param nvg NVGContextWrapper
function Stage:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then return end
    nvgSave(nvg)
    nvgIntersectScissor(nvg, l.x, l.y, l.w, l.h)

    local ink = INK[self.index_]
    -- 氛围底色：封面图铺满画面外圈，叠加墨色渐变（原作 --ambient-image + --track-wash）。
    local base = self:Image(string.format("bg%02d.png", self.index_))
    if base < 0 then base = self:Image(string.format("bg%02d.jpg", self.index_)) end
    if base >= 0 then
        local bw, bh = nvgImageSize(nvg, base)
        if bw > 0 then
            local cover = math.max(l.w / bw, l.h / bh) * 1.18
            nvgGlobalAlpha(nvg, 0.72)
            nvgBeginPath(nvg)
            nvgRect(nvg, l.x, l.y, l.w, l.h)
            nvgFillPaint(nvg, nvgImagePattern(nvg, l.x + (l.w - bw * cover) * 0.5,
                l.y + (l.h - bh * cover) * 0.5, bw * cover, bh * cover, 0, base, 1.0))
            nvgFill(nvg)
            nvgGlobalAlpha(nvg, 1.0)
        end
    end
    nvgBeginPath(nvg)
    nvgRect(nvg, l.x, l.y, l.w, l.h)
    nvgFillColor(nvg, nvgRGBA(
        math.floor(ink[1] * 255), math.floor(ink[2] * 255), math.floor(ink[3] * 255), 72))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgRect(nvg, l.x, l.y, l.w, l.h)
    nvgFillColor(nvg, nvgRGBA(23, 19, 19, 184))
    nvgFill(nvg)

    -- 整屏竖版画布：宽度取屏宽与屏高比例中较小者。
    local scale = math.min(l.w / CW, l.h / CH)
    local w, h = CW * scale, CH * scale
    local ox = l.x + (l.w - w) * 0.5
    local oy = l.y + (l.h - h) * 0.5

    -- 整个场景（背景 + 前景 + 界面）以画布原点为基准绘制。
    local function PaintScene(alpha, index, time, entry)
        nvgSave(nvg)
        nvgTranslate(nvg, ox, oy)
        nvgScale(nvg, scale, scale)
        nvgGlobalAlpha(nvg, alpha)
        self:Paint(nvg, index, time, entry, false)
        nvgRestore(nvg)
    end

    if self.switch_ < 1.0 then
        local p = self.switch_
        -- 原作：滑行 520ms，背景 620ms 交叉淡化，人物层横向滑出滑入。
        local glide = 1 - (1 - p) ^ 2.6
        local dissolve = math.min(1.0, p / 0.94)
        local travel = self.direction_ * 0.68 * w
        -- 新背景铺底。
        nvgSave(nvg)
        nvgTranslate(nvg, ox, oy)
        nvgScale(nvg, scale, scale)
        self:PaintBackground(nvg, self.index_, self.time_)
        nvgRestore(nvg)
        -- 旧背景淡出。
        nvgSave(nvg)
        nvgTranslate(nvg, ox, oy)
        nvgScale(nvg, scale, scale)
        nvgGlobalAlpha(nvg, 1 - dissolve)
        self:PaintBackground(nvg, self.prevIndex_, self.prevTime_)
        nvgRestore(nvg)
        -- 只让人物/物件层滑动；界面层固定不动，避免控件与烘焙界面错位。
        nvgSave(nvg)
        nvgTranslate(nvg, ox - travel * glide, oy)
        nvgScale(nvg, scale, scale)
        nvgGlobalAlpha(nvg, 1 - glide)
        self:Paint(nvg, self.prevIndex_, self.prevTime_, 0, true)
        nvgRestore(nvg)
        nvgSave(nvg)
        nvgTranslate(nvg, ox + travel * (1 - glide), oy)
        nvgScale(nvg, scale, scale)
        nvgGlobalAlpha(nvg, 0.3 + 0.7 * glide)
        self:Paint(nvg, self.index_, self.time_, 0, true)
        nvgRestore(nvg)
        -- 新界面上固定绘制，切换一开始就位于正确位置。
        nvgSave(nvg)
        nvgTranslate(nvg, ox, oy)
        nvgScale(nvg, scale, scale)
        self:PaintInterface(nvg, self.index_)
        nvgRestore(nvg)
    else
        -- 稳定态：人物层不做入场位移，界面层单独静态绘制。
        PaintScene(1.0, self.index_, self.time_, 0)
        nvgSave(nvg)
        nvgTranslate(nvg, ox, oy)
        nvgScale(nvg, scale, scale)
        self:PaintInterface(nvg, self.index_)
        nvgRestore(nvg)
    end

    -- 画布内的控件与时间码（切换动画结束后才稳定描画）。
    if self.switch_ >= 1.0 then
        nvgSave(nvg)
        nvgTranslate(nvg, ox, oy)
        nvgScale(nvg, scale, scale)
        local r, g, b = math.floor(ink[1] * 255), math.floor(ink[2] * 255), math.floor(ink[3] * 255)

        -- 进度条轨道与已播放部分。
        local left, width = SEEK_RECT[1] / 100 * CW, SEEK_RECT[3] / 100 * CW
        local barY = (SEEK_RECT[2] / 100 + SEEK_RECT[4] / 200) * CH
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, left, barY - 1.5, width, 3, 1.5)
        nvgFillColor(nvg, nvgRGBA(r, g, b, 64))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, left, barY - 1.5, width * self.ratio_, 3, 1.5)
        nvgFillColor(nvg, nvgRGBA(r, g, b, 220))
        nvgFill(nvg)

        -- 原作把各首自绘的 progress-dot 全部 display:none，唯一可见的是通用滑块圆点，
        -- 位置 = 播放比例，直径 clamp(11px, 2.4cqw, 16px)，纵向在轨道中线。
        -- 只在确实有音频时画圆点，避免时长未知时停在左端。
        if self.duration_ and self.duration_ > 0 then
            local tx = left + width * self.ratio_
            local dotR = math.max(5.5, math.min(8.0, CW * 0.012))
            nvgBeginPath(nvg)
            nvgCircle(nvg, tx, barY, dotR)
            nvgFillColor(nvg, nvgRGBA(r, g, b, 255))
            nvgFill(nvg)
            nvgStrokeWidth(nvg, 2.5)
            nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 230))
            nvgStroke(nvg)
        end

        -- 第 3 首界面图里的总时长被挖空，必须自绘；其余场景总时长已烘焙在界面图里。
        local overlay = UI_OVERLAY[self.index_]
        self.needsTotal_ = self.index_ == 3 or (not overlay) or self:Image(overlay) < 0
        self:PaintControls(nvg, r, g, b)
        nvgRestore(nvg)
    end

    -- 两侧柔和压暗，贴合原作 stage-wrap 的渐变遮罩。
    local side = nvgLinearGradient(nvg, l.x, l.y, l.x + l.w * 0.09, l.y,
        nvgRGBA(23, 19, 19, 107), nvgRGBA(23, 19, 19, 0))
    nvgBeginPath(nvg)
    nvgRect(nvg, l.x, l.y, l.w * 0.09, l.h)
    nvgFillPaint(nvg, side)
    nvgFill(nvg)
    local side2 = nvgLinearGradient(nvg, l.x + l.w, l.y, l.x + l.w * 0.91, l.y,
        nvgRGBA(23, 19, 19, 107), nvgRGBA(23, 19, 19, 0))
    nvgBeginPath(nvg)
    nvgRect(nvg, l.x + l.w * 0.91, l.y, l.w * 0.09, l.h)
    nvgFillPaint(nvg, side2)
    nvgFill(nvg)

    nvgRestore(nvg)
end

-- 控件图标：与热区中线对齐，尺寸按画布像素给定。
local function IconBox(r)
    local cx = (r[1] + r[3] * 0.5) / 100 * CW
    local cy = (r[2] + r[4] * 0.5) / 100 * CH
    local w = BTN_ICON_W * CW
    return cx, cy, w
end

---@param nvg NVGContextWrapper
---@param r integer
---@param g integer
---@param b integer
function Stage:PaintControls(nvg, r, g, b)
    local fg = nvgRGBA(r, g, b, 255)

    local function Skip(hit, flip)
        local cx, cy, w = IconBox(HIT[hit])
        local h = w * 0.8
        local dir = flip and -1 or 1
        nvgSave(nvg)
        nvgTranslate(nvg, cx, cy)
        nvgScale(nvg, dir, 1)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, -w * 0.5, -h * 0.42, w * 0.14, h * 0.84, w * 0.07)
        nvgFillColor(nvg, fg)
        nvgFill(nvg)
        for i = 0, 1 do
            local x0 = -w * 0.30 + i * w * 0.33
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, x0, -h * 0.42)
            nvgLineTo(nvg, x0 + w * 0.40, 0)
            nvgLineTo(nvg, x0, h * 0.42)
            nvgClosePath(nvg)
            nvgFillColor(nvg, fg)
            nvgFill(nvg)
        end
        nvgRestore(nvg)
    end
    Skip("prev", true)
    Skip("next", false)

    local cx, cy, w = IconBox(HIT.toggle)
    local h = w * 0.92
    if self.playing_ then
        local bw = w * 0.20
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, cx - bw * 0.5 - w * 0.14, cy - h * 0.5, bw, h, bw * 0.35)
        nvgRoundedRect(nvg, cx - bw * 0.5 + w * 0.14, cy - h * 0.5, bw, h, bw * 0.35)
        nvgFillColor(nvg, fg)
        nvgFill(nvg)
    else
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - w * 0.26, cy - h * 0.5)
        nvgLineTo(nvg, cx + w * 0.34, cy)
        nvgLineTo(nvg, cx - w * 0.26, cy + h * 0.5)
        nvgClosePath(nvg)
        nvgFillColor(nvg, fg)
        nvgFill(nvg)
    end

    -- 时间码：原作 syncProgressUI 显示的是真实播放时间/时长，不做每首起点偏移。
    local x0 = SEEK_RECT[1] / 100 * CW
    local x1 = (SEEK_RECT[1] + SEEK_RECT[3]) / 100 * CW
    local ty = (SEEK_RECT[2] / 100 + SEEK_RECT[4] / 200) * CH + 16
    if not self.duration_ or self.duration_ <= 0 then return end
    local elapsed = self.position_
    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, 27)
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(nvg, nvgRGBA(r, g, b, 235))
    nvgText(nvg, x0, ty, FormatTime(elapsed))
    if self.needsTotal_ then
        nvgTextAlign(nvg, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
        nvgText(nvg, x1, ty, FormatTime(self.duration_))
    end
end

---@param x number
---@param y number
---@return number|nil
function Stage:SeekRatioAt(x, y)
    local l = self:GetAbsoluteLayoutForHitTest()
    if l.w <= 0 or l.h <= 0 then return nil end
    local scale = math.min(l.w / CW, l.h / CH)
    local w, h = CW * scale, CH * scale
    local ox = l.x + (l.w - w) * 0.5
    local oy = l.y + (l.h - h) * 0.5
    if x < ox or x > ox + w then return nil end
    local v = (y - oy) / h
    local v0, v1 = SEEK_RECT[2] / 100, (SEEK_RECT[2] + SEEK_RECT[4]) / 100
    -- 轨道只有几个像素高，纵向给一点容差，但必须窄于它的上方按钮行。
    if v < v0 - 0.010 or v > v1 + 0.010 then return nil end
    local u = ((x - ox) / w - SEEK_RECT[1] / 100) / (SEEK_RECT[3] / 100)
    return math.max(0, math.min(1, u))
end

---@param x number
---@param y number
---@return number|nil, number|nil
function Stage:CanvasUV(x, y)
    local l = self:GetAbsoluteLayoutForHitTest()
    if l.w <= 0 or l.h <= 0 then return nil end
    local scale = math.min(l.w / CW, l.h / CH)
    local w, h = CW * scale, CH * scale
    local ox = l.x + (l.w - w) * 0.5
    local oy = l.y + (l.h - h) * 0.5
    if x < ox or x > ox + w or y < oy or y > oy + h then return nil end
    return (x - ox) / w, (y - oy) / h
end

-- 注意不要覆盖 Widget:HitTest(x, y)——那是框架判断组件是否被点中的矩形命中检测。
---@param u number
---@param v number
---@return string|nil
function Stage:HitControl(u, v)
    for name, r in pairs(HIT) do
        if u >= r[1] / 100 and u <= (r[1] + r[3]) / 100
            and v >= r[2] / 100 and v <= (r[2] + r[4]) / 100 then
            return name
        end
    end
    local rx, ry, rw, rh = SEEK_RECT[1] / 100, SEEK_RECT[2] / 100, SEEK_RECT[3] / 100, SEEK_RECT[4] / 100
    if u >= rx and u <= rx + rw and v >= ry and v <= ry + rh then return "seek" end
    return nil
end

---@param x number
---@param y number
---@return nil
function Stage:BeginPress(x, y)
    self.pressing_ = true
    self.pressStart_ = self.clock_
    self.pressX_ = x
    self.pressY_ = y
    self.moved_ = false
    self.dragging_ = false
    -- 按钮热区优先，进度条只在按钮行之外生效。
    local u, v = self:CanvasUV(x, y)
    local hit = u and self:HitControl(u, v) or nil
    if hit and hit ~= "seek" then
        self.pressHit_ = hit
        return
    end
    local ratio = self:SeekRatioAt(x, y)
    if ratio then
        self.pressHit_ = "seek"
        self.pressRatio_ = ratio
        return
    end
    self.pressHit_ = hit
end

---@param x number
---@param y number
function Stage:DragTo(x, y)
    if self.pressHit_ ~= "seek" then return end
    local ratio = self:SeekRatioAt(x, y)
    if ratio then
        self.ratio_ = ratio
        self.dragging_ = true
        if self.onSeek_ then self.onSeek_(ratio, true) end
    end
end

---@param x number
---@param y number
---@return boolean wasAction
function Stage:EndPress(x, y)
    local hit = self.pressHit_
    self.pressHit_ = nil
    self.pressing_ = false
    if hit == nil then return false end
    if hit == "seek" then
        local ratio = self:SeekRatioAt(x, y) or self.pressRatio_
        self.ratio_ = ratio
        if self.onSeek_ then self.onSeek_(ratio, false) end
        self.dragging_ = false
        return true
    end
    if self.onAction_ then self.onAction_(hit) end
    return true
end

---@param x number
---@param y number
---@return boolean
function Stage:SwipeFrom(x, y)
    local dx, dy = x - self.pressX_, y - self.pressY_
    if math.abs(dx) >= SWIPE_MIN and math.abs(dx) > math.abs(dy) * 1.3 then
        self.pressHit_ = nil
        if self.onAction_ then self.onAction_(dx < 0 and "next" or "prev") end
        return true
    end
    return false
end

---@param x number
---@param y number
---@param button integer
function Stage:OnMouseDown(x, y, button)
    if button ~= MOUSEB_LEFT then return end
    self:BeginPress(x, y)
end

---@param x number
---@param y number
---@param button integer
function Stage:OnMouseUp(x, y, button)
    if not self.pressing_ then return end
    if self.pressHit_ then
        self:EndPress(x, y)
    else
        self.pressing_ = false
    end
end

---@param event PointerEvent
function Stage:OnPointerDown(event)
    self:BeginPress(event.x, event.y)
end

---@param event PointerEvent
function Stage:OnPointerMove(event)
    if not self.pressing_ then return end
    if self.pressHit_ == "seek" then
        self:DragTo(event.x, event.y)
    end
end

---@param event PointerEvent
function Stage:OnPointerUp(event)
    if not self.pressing_ then return end
    if self.pressHit_ ~= "seek" and self:SwipeFrom(event.x, event.y) then
        self.pressing_ = false
        return
    end
    if self.pressHit_ then
        self:EndPress(event.x, event.y)
    else
        self.pressing_ = false
    end
end

---@param event PointerEvent
function Stage:OnPointerCancel(event)
    self.pressHit_ = nil
    self.pressing_ = false
    self.dragging_ = false
end

---@param dt number
function Stage:Update(dt)
    self.clock_ = self.clock_ + dt
    if self.switch_ < 1.0 then
        self.switch_ = math.min(1.0, self.switch_ + dt / 0.52)
    end
    local index, position, playing = 1, 0.0, false
    local duration = 0.0
    if self.getter_ then
        local ratio
        index, position, playing, ratio, duration = self.getter_()
        if ratio and not self.dragging_ then
            self.ratio_ = math.max(0, math.min(1, ratio))
        end
    end
    index = math.floor(tonumber(index) or 1)
    if index < 1 then index = 1 elseif index > 12 then index = 12 end
    playing = playing == true
    if index ~= self.index_ then
        -- 切换时冻结上一张画面最后渲染到的时间，避免旧场景在滑出时突然跳到 0 重新开始。
        self.prevIndex_ = self.index_
        self.prevTime_ = self.time_
        self.direction_ = (index == self.index_ - 1 or (self.index_ == 1 and index == 12)) and -1 or 1
        self.index_ = index
        self.switch_ = 0.0
        self.pressHit_ = nil
        self.pressing_ = false
        self.dragging_ = false
    end
    self.playing_ = playing
    -- 画面时间只跟随音频：暂停时停在当前帧，拖动进度条时同步跳帧。
    self.time_ = math.max(0, tonumber(position) or 0.0)
    self.position_ = self.time_
    self.duration_ = tonumber(duration) or 0.0
end

---@param getter fun(): integer, number, boolean, number, number
---@param options? table
---@return Widget
local function Create(getter, options)
    options = options or {}
    local widget = Stage {
        getter = getter,
        onAction = options.onAction,
        onSeek = options.onSeek,
    }
    widget:Prepare(1)
    return widget
end

return { Create = Create, SceneCount = 12 }
