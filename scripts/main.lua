-- 沃玛音乐播放器：按原作网页播放器移植。
-- 整屏居中显示原作竖版画布（1111×1932），播放/切换控件画在画布内，
-- 左右滑动切歌，横竖屏都只是画布缩放到最大可用尺寸。
local UI = require("urhox-libs/UI")
local Tracks = require("Warma.Tracks")
local Stage = require("Warma.Stage")
local Widget = require("urhox-libs/UI/Core/Widget")

local CONFIG = { Title = "沃玛音乐播放器" }
local SAVE_PATH = "warma-player.json"
local CW, CH = 1111.0, 1932.0

---@type integer
local currentTrackIndex = 1
---@type number
local playbackTimeSeconds = 0.0
---@type boolean
local playing = false
---@type number
local volume_ = 0.8
---@type boolean
local seeking_ = false
---@type number
local seekHold_ = 0.0
---@type Sound[]
local sounds_ = {}
---@type integer
local loadedCount_ = 0
---@type integer|nil
local pendingPlayIndex_ = nil
---@type Scene|nil
local audioScene_ = nil
---@type Node|nil
local musicNode_ = nil
---@type SoundSource|nil
local musicSource_ = nil
---@type Panel|nil
local uiRoot_ = nil
---@type Widget|nil
local stage_ = nil
-- 声源刚换曲目时 timePosition 可能仍是上一首的，短时间内禁止回读。
local switching_ = false
local switchHold_ = 0.0
-- StopImmediate 会立刻触发一次 SoundFinished，紧跟着把画面时间写成整首长度。
-- 主动停止（切歌、拖到结尾、关闭）后短时间内忽略该事件。
local finishGuardUntil_ = 0.0

local function BeginSwitch(hold)
    switching_ = true
    switchHold_ = hold or 0.2
end

local function SuppressFinish()
    finishGuardUntil_ = os.clock() + 0.15
end

local function GetSound()
    return sounds_[currentTrackIndex]
end

local function Duration()
    local sound = GetSound()
    return sound and sound.length or 0.0
end

local function PersistPreferences()
    local ok, encoded = pcall(cjson.encode, { volume = volume_ })
    if not ok then return end
    local file = File(SAVE_PATH, FILE_WRITE)
    if file and file:IsOpen() then
        file:WriteString(encoded)
        file:Close()
    end
end

local function LoadPreferences()
    if not fileSystem:FileExists(SAVE_PATH) then return end
    local file = File(SAVE_PATH, FILE_READ)
    if not file or not file:IsOpen() then return end
    local text = file:ReadString()
    file:Close()
    local ok, data = pcall(cjson.decode, text)
    if ok and type(data) == "table" and type(data.volume) == "number" then
        volume_ = math.max(0, math.min(1, data.volume))
    end
end

---@type boolean
local finished_ = false
-- 暂停后延迟恢复所需的位置（URL 上必须等 Stop 的恢复完成再 Seek，否则回落到 0）。
---@type number|nil
local restoreAt_ = nil
---@type number
local restoreFrame_ = 0
---@type number
local frameCount_ = 0

-- 剩余时长为 0 或极短时把位置钉在结尾附近，避免 Seek(length) 回绕成 0。
---@param from number
---@param total number
local function EffectiveSeek(from, total)
    if total <= 0 then return 0 end
    if from >= total - 0.03 then return total - 0.12 end
    return from
end

local function StartPlayback(index, seekTo)
    local sound = sounds_[index]
    if not sound or not musicSource_ then
        pendingPlayIndex_ = index
        return false
    end
    pendingPlayIndex_ = nil
    currentTrackIndex = index
    BeginSwitch(0.2)
    -- 同一曲目下重新起播若仍走 Stop，会立刻触发 SoundFinished；先挡掉。
    if musicSource_.playing then SuppressFinish() end
    musicSource_:StopImmediate()
    local target = EffectiveSeek(seekTo or 0, sound.length or 0)
    musicSource_:Play(sound, 0, volume_)
    if target > 0 then musicSource_:Seek(target) end
    playbackTimeSeconds = target
    playing = true
    finished_ = target >= (sound.length or 0) - 0.05
    -- 从中间位置恢复时，几帧后复核一次，防止 URL Stop 的恢复把位置冲回 0。
    restoreAt_ = target > 0.5 and target or nil
    restoreFrame_ = frameCount_
    return true
end

-- 设备尚未就绪（网页首次手势前、无输出设备）时，声源也能按时间推进；
-- 这里让声源始终"在播放"，保证画面动画与播放键状态一致。
-- 未真正起播（暂无设备）时记下待播位置，解锁后从该处继续。
local function ArmSource(index, from)
    local sound = sounds_[index]
    if not sound or not musicSource_ then return end
    BeginSwitch(0.2)
    if musicSource_.playing then SuppressFinish() end
    musicSource_:StopImmediate()
    local target = EffectiveSeek(from or 0, sound.length or 0)
    musicSource_:Play(sound, 0, volume_)
    if target > 0 then musicSource_:Seek(target) end
    playbackTimeSeconds = target
    playing = true
    finished_ = false
    restoreAt_ = target > 0.5 and target or nil
    restoreFrame_ = frameCount_
end

local function PausePlayback()
    if playing and musicSource_ then
        playbackTimeSeconds = musicSource_.timePosition
        -- StopImmediate 会把播放位置清零并触发一次 SoundFinished，主动挡掉。
        SuppressFinish()
        musicSource_:StopImmediate()
        playing = false
    end
end

---@param index integer
---@param autoPlay boolean
local function Select(index, autoPlay)
    if index < 1 then index = 12 elseif index > 12 then index = 1 end
    BeginSwitch(0.2)
    if musicSource_ then
        if musicSource_.playing then SuppressFinish() end
        musicSource_:StopImmediate()
    end
    currentTrackIndex = index
    playbackTimeSeconds = 0.0
    playing = false
    finished_ = false
    restoreAt_ = nil
    pendingPlayIndex_ = nil
    seeking_ = false
    if autoPlay then StartPlayback(index, 0) end
end

local function TogglePlayback()
    if playing then
        PausePlayback()
    elseif not GetSound() then
        pendingPlayIndex_ = currentTrackIndex
    else
        -- 暂停在结尾时再点播放应从头开始，而不是卡在结尾不动。
        StartPlayback(currentTrackIndex, finished_ and 0 or playbackTimeSeconds)
    end
end

---@param ratio number
---@param isDrag boolean|nil
local function SeekRatio(ratio, isDrag)
    local sound = GetSound()
    if not sound then return end
    ratio = math.max(0, math.min(1, ratio))
    local target = EffectiveSeek(ratio * sound.length, sound.length or 0)
    playbackTimeSeconds = target
    finished_ = target >= (sound.length or 0) - 0.05
    if musicSource_ and playing then
        musicSource_:Seek(target)
    end
    if isDrag then
        -- 拖动期间暂停时间回读，避免进度圆点被回写到旧位置。
        seeking_ = true
        seekHold_ = 0.25
    end
end

---@param eventType string
---@param eventData KeyDownEventData
function HandleKeyDown(eventType, eventData)
    UnlockAudio()
    local key = eventData["Key"]:GetInt()
    if key == KEY_SPACE then
        TogglePlayback()
    elseif key == KEY_LEFT then
        Select(currentTrackIndex - 1, playing)
    elseif key == KEY_RIGHT then
        Select(currentTrackIndex + 1, playing)
    end
end

---@param eventType string
---@param eventData ResourceBackgroundLoadedEventData
function HandleResourceLoaded(eventType, eventData)
    local name = eventData:GetString("ResourceName")
    for index, track in ipairs(Tracks) do
        if name == track.path or string.find(name, track.path, 1, true) then
            if eventData:GetBool("Success") then
                local sound = eventData:GetPtr("Resource") --[[@as Sound]]
                if sound then
                    sounds_[index] = sound
                    loadedCount_ = math.min(12, loadedCount_ + 1)
                    print(string.format("[Warma] 载入 %s（%.1f 秒）", track.path, sound.length))
                end
            else
                print("[Warma] 音频载入失败：" .. track.path)
            end
            if pendingPlayIndex_ == index and pendingPlayIndex_ == currentTrackIndex then
                StartPlayback(index, playbackTimeSeconds)
            end
            return
        end
    end
end

---@param eventType string
---@param eventData SoundFinishedEventData
function HandleSoundFinished(eventType, eventData)
    -- 原作播完停在结尾，不自动切下一首。
    if eventData:GetPtr("SoundSource") ~= musicSource_ then return end
    -- 主动 Stop 触发的完成事件位置会被清零，忽略，画面停在用户看到的位置。
    if os.clock() < finishGuardUntil_ then return end
    playbackTimeSeconds = Duration()
    playing = false
    finished_ = true
end

---@type boolean
local audioUnlocked_ = false
---@type integer
local gestureCount_ = 0

-- 浏览器/宿主需要一次用户手势才能播放声音；手势到来时补一次设备初始化并恢复混音。
function UnlockAudio()
    gestureCount_ = gestureCount_ + 1
    local mixerWasRunning = audio.playing
    if not audio.initialized then
        audio:SetMode(50, 44100, true, true)
    end
    if audio.initialized then
        audio:Play()
    end
    audio:ResumeAll()
    audio:SetMasterGain(SOUND_MASTER, 1.0)
    audio:SetMasterGain(SOUND_MUSIC, 1.0)
    audioUnlocked_ = true
    if not musicSource_ then return end
    musicSource_:SetGain(volume_)
    -- 混音器此前没跑起来（或还在解锁早期）时重新起播，避免手势前那次 Play 没有真正出声。
    if playing and GetSound() and (not mixerWasRunning or gestureCount_ <= 2) then
        -- 解锁前若已停在结尾，恢复手势不应把它拉回 0。
        local resume = finished_ and math.max(0.0, Duration() - 0.12) or playbackTimeSeconds
        ArmSource(currentTrackIndex, resume)
    end
end

function Start()
    graphics.windowTitle = CONFIG.Title
    LoadPreferences()

    UI.Init({
        fonts = { { family = "sans", weights = { normal = "Fonts/MiSans-Regular.ttf" } } },
        scale = UI.Scale.DEFAULT,
    })

    audioScene_ = Scene()
    musicNode_ = audioScene_:CreateChild("WarmaMusicPlayer")
    musicSource_ = musicNode_:CreateComponent("SoundSource") --[[@as SoundSource]]
    musicSource_:SetSoundType(SOUND_MUSIC)
    musicSource_:SetGain(volume_)
    audio:SetMasterGain(SOUND_MASTER, 1.0)
    audio:SetMasterGain(SOUND_MUSIC, 1.0)
    -- 原生平台这里就能初始化出声；网页会失败，等首次点击/触摸/按键再补。
    if not audio.initialized then
        audio:SetMode(50, 44100, true, true)
    end
    if audio.initialized then
        audio:Play()
        audioUnlocked_ = true
    end

    stage_ = Stage.Create(function()
        local ratio = Duration() > 0 and (playbackTimeSeconds / Duration()) or 0
        return currentTrackIndex, playbackTimeSeconds, playing, ratio, Duration()
    end, {
        onAction = function(action)
            UnlockAudio()
            if action == "toggle" then TogglePlayback()
            elseif action == "prev" then Select(currentTrackIndex - 1, playing)
            elseif action == "next" then Select(currentTrackIndex + 1, playing)
            end
        end,
        onSeek = function(ratio, isDrag)
            UnlockAudio()
            SeekRatio(ratio, isDrag)
        end,
    })
    stage_:SetStyle({ width = "100%", height = "100%" })

    -- 署名用背景色（与整体深色背景一致），低调地叠在左下角。
    local creditColor = { 23, 19, 19, 210 }
    local creditRoot = UI.Panel {
        position = "absolute", left = 18, bottom = 16,
        flexDirection = "column", gap = 2, pointerEvents = "none",
        children = {},
    }
    for _, name in ipairs({ "woryi", "余空青Fargo", "沃玛" }) do
        local label = UI.Label {
            text = name, fontSize = 13, color = creditColor,
            pointerEvents = "none",
        }
        creditRoot:AddChild(label)
    end

    uiRoot_ = UI.Panel {
        id = "gameUI", width = "100%", height = "100%",
        backgroundColor = { 23, 19, 19, 255 },
        children = {
            stage_,
            creditRoot,
        },
    }

    UI.SetRoot(uiRoot_)

    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("KeyDown", "HandleKeyDown")
    SubscribeToEvent("ResourceBackgroundLoaded", "HandleResourceLoaded")
    SubscribeToEvent("SoundFinished", "HandleSoundFinished")

    -- 12 首曲目都已进 preload 组，直接同步取，避免后台载入期间按播放没反应。
    for index, track in ipairs(Tracks) do
        local sound = cache:GetResource("Sound", track.path) --[[@as Sound]]
        if sound then
            sounds_[index] = sound
            loadedCount_ = loadedCount_ + 1
        else
            cache:BackgroundLoadResource("Sound", track.path, true)
        end
    end
    print(string.format("=== %s 就绪，已载入 %d/12 首 ===", CONFIG.Title, loadedCount_))
    -- 默认从第一首开始播放；声音在首次点击/触摸/按键后解除。
    ArmSource(currentTrackIndex, 0)
end

function Stop()
    if musicSource_ then musicSource_:StopImmediate() end
    UI.Shutdown()
end

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    frameCount_ = frameCount_ + 1
    if seeking_ then
        seekHold_ = seekHold_ - dt
        if seekHold_ <= 0 then seeking_ = false end
    end
    if switching_ then
        -- 混音线程换成新声源前的 timePosition 还是上一首的，等保护窗口结束再回读。
        switchHold_ = switchHold_ - dt
        if switchHold_ <= 0 then switching_ = false end
    end
    -- 暂停恢复：URL 上 Stop 的恢复可能比 Play+Seek 晚几帧到达，位置会被冲回 0。
    -- 起播后过几帧再补一次 Seek，确保从暂停处继续。
    if restoreAt_ then
        if frameCount_ - restoreFrame_ >= 3 then
            local position_ = musicSource_ and musicSource_:GetTimePosition() or 0
            if playing and musicSource_ and position_ < restoreAt_ - 0.5 then
                musicSource_:Seek(restoreAt_)
            end
            restoreAt_ = nil
        end
    end
    if playing and musicSource_ and not seeking_ and not switching_ then
        playbackTimeSeconds = musicSource_.timePosition
    end
end
